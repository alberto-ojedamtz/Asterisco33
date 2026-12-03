//! Puente entre Flutter y el núcleo Rust de open_oura / open_health.
//!
//! Flutter se encarga del Bluetooth (flutter_blue_plus): conecta con el anillo,
//! entrega cada notificación con [`RingLink::push_frame`] y escribe en la
//! característica de escritura cada trama que llega por [`RingLink::outgoing`].
//! Toda la lógica del protocolo (autenticación, emparejar, sincronizar,
//! decodificar eventos y guardarlos en SQLite) vive en Rust.

use std::sync::{Arc, Mutex};

use oura_core::RingSession;
use oura_link::OuraClient;
use oura_protocol::protocol::{feature, feature_mode};
use tokio::sync::broadcast;

use crate::frb_generated::StreamSink;
use crate::internal::{
    on_runtime, parse_key, DartTransport, ProgressSink, SinkWriter, WriterHandle,
};

#[flutter_rust_bridge::frb(init)]
pub fn init_app() {
    flutter_rust_bridge::setup_default_user_utils();
}

/// UUIDs GATT del anillo (iguales en Gen3, Gen4 y Ring 5).
#[flutter_rust_bridge::frb(sync)]
pub fn oura_service_uuid() -> String {
    oura_protocol::protocol::OURA_SERVICE.to_string()
}
#[flutter_rust_bridge::frb(sync)]
pub fn oura_write_uuid() -> String {
    oura_protocol::protocol::OURA_WRITE.to_string()
}
#[flutter_rust_bridge::frb(sync)]
pub fn oura_notify_uuid() -> String {
    oura_protocol::protocol::OURA_NOTIFY.to_string()
}

/// Progreso de una sincronización, para mostrar en la interfaz.
pub struct SyncProgress {
    pub stage: String,
    pub bytes_left: u64,
    pub events_synced: u32,
}

pub struct PairResult {
    pub serial: String,
    /// Única copia de la clave del anillo: guárdala antes de cualquier otra cosa.
    pub key_hex: String,
    pub minted: bool,
}

pub struct SyncResult {
    pub serial: String,
    pub events_synced: u32,
    pub inserted: u32,
    pub next_cursor: u32,
}

/// Una conexión viva con el anillo.
pub struct RingLink {
    session: Arc<RingSession>,
    tx: broadcast::Sender<Vec<u8>>,
    writer: Arc<SinkWriter>,
    progress: Arc<Mutex<Option<StreamSink<SyncProgress>>>>,
}

impl RingLink {
    #[flutter_rust_bridge::frb(sync)]
    pub fn new() -> RingLink {
        let writer = Arc::new(SinkWriter::default());
        let session = RingSession::new(Box::new(WriterHandle(writer.clone())));
        let (tx, _) = broadcast::channel(8192);
        RingLink {
            session,
            tx,
            writer,
            progress: Arc::new(Mutex::new(None)),
        }
    }

    /// Dart escucha este stream y escribe cada trama en la característica de escritura.
    pub fn outgoing(&self, sink: StreamSink<Vec<u8>>) {
        *self.writer.sink.lock().unwrap() = Some(sink);
    }

    /// Dart escucha aquí el progreso de cada sincronización.
    pub fn progress(&self, sink: StreamSink<SyncProgress>) {
        *self.progress.lock().unwrap() = Some(sink);
    }

    /// Dart entrega aquí cada notificación que llega del anillo.
    #[flutter_rust_bridge::frb(sync)]
    pub fn push_frame(&self, data: Vec<u8>) {
        self.session.push_frame(data.clone());
        let _ = self.tx.send(data);
    }

    #[flutter_rust_bridge::frb(sync)]
    pub fn cancel(&self, reason: String) {
        self.session.cancel(reason);
    }

    /// Empareja un anillo **restablecido de fábrica**: instala una clave nueva
    /// (o `existing_key_hex` si ya tenías una) y verifica que autentica.
    pub async fn pair(&self, existing_key_hex: Option<String>) -> anyhow::Result<PairResult> {
        let session = self.session.clone();
        on_runtime(async move {
            let r = session.pair(existing_key_hex).await?;
            Ok(PairResult {
                serial: r.serial,
                key_hex: r.key_hex,
                minted: r.minted,
            })
        })
        .await
    }

    /// Autentica, sincroniza la hora y descarga el historial de eventos a SQLite.
    /// Es incremental: se puede repetir y continúa donde se quedó.
    pub async fn sync(&self, db_path: String, key_hex: String) -> anyhow::Result<SyncResult> {
        let session = self.session.clone();
        let progress = self.progress.clone();
        on_runtime(async move {
            let r = session
                .sync(db_path, key_hex, Box::new(ProgressSink(progress)))
                .await?;
            Ok(SyncResult {
                serial: r.serial,
                events_synced: r.events_synced,
                inserted: r.inserted,
                next_cursor: r.next_cursor,
            })
        })
        .await
    }

    /// Tras emparejar el anillo nosotros mismos, las mediciones automáticas de
    /// pulso diurno y SpO2 vienen apagadas. Esto las enciende y devuelve el estado.
    pub async fn enable_measurements(&self, key_hex: String) -> anyhow::Result<Vec<String>> {
        let transport = DartTransport {
            tx: self.tx.clone(),
            writer: self.writer.clone(),
        };
        on_runtime(async move {
            let key = parse_key(&key_hex)?;
            let client = OuraClient::new(transport);
            client.authenticate(&key).await?;
            client
                .set_feature_mode(feature::DAYTIME_HR, feature_mode::AUTOMATIC)
                .await?;
            client
                .set_feature_mode(feature::SPO2, feature_mode::AUTOMATIC)
                .await?;
            let mut out = Vec::new();
            for (label, id) in [
                ("Pulso diurno", feature::DAYTIME_HR),
                ("Pulso en ejercicio", feature::EXERCISE_HR),
                ("SpO2", feature::SPO2),
                ("Pulso en reposo", feature::RESTING_HR),
            ] {
                match client.feature_status(id).await {
                    Ok(s) => out.push(format!("{label}: modo {} estado {}", s.mode, s.state)),
                    Err(e) => out.push(format!("{label}: error {e}")),
                }
            }
            Ok(out)
        })
        .await
    }
}

/// Resumen completo (noches, vitales, actividad…) en JSON, el mismo que usa open_health.
pub fn summary_json(db_path: String, tz_offset_hours: i64) -> String {
    oura_core::summary_json(db_path, tz_offset_hours)
}

/// Resumen rápido de la base de datos (conteos, últimos valores).
pub fn quick_summary_json(db_path: String) -> String {
    oura_core::quick_summary_json(db_path)
}

/// Pulso por hora de los últimos `days` días.
pub fn hourly_hr_json(db_path: String, tz_offset_hours: i64, days: u32) -> String {
    oura_core::hourly_hr_json(db_path, tz_offset_hours, days)
}

/// Copia la base de datos (sin la clave) para exportarla.
pub fn export_database(db_path: String, out_path: String) -> anyhow::Result<()> {
    oura_core::export_database(db_path, out_path)?;
    Ok(())
}

#[flutter_rust_bridge::frb(sync)]
pub fn core_version() -> String {
    oura_core::core_version()
}
