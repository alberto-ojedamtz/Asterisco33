//! Piezas internas que no se exponen a Dart.

use std::sync::{Arc, Mutex, OnceLock};

use async_trait::async_trait;
use oura_core::{BleWriter, SyncProgressListener};
use oura_link::transport::Transport;
use oura_link::OuraClient;
use oura_protocol::protocol::{feature, feature_mode};
use tokio::sync::broadcast;

use crate::api::ring::SyncProgress;
use crate::frb_generated::StreamSink;

/// Runtime de tokio compartido: el núcleo usa `tokio::select!` y temporizadores.
pub(crate) fn runtime() -> &'static tokio::runtime::Runtime {
    static RT: OnceLock<tokio::runtime::Runtime> = OnceLock::new();
    RT.get_or_init(|| {
        tokio::runtime::Builder::new_multi_thread()
            .worker_threads(2)
            .enable_all()
            .thread_name("oura-core")
            .build()
            .expect("tokio runtime")
    })
}

pub(crate) async fn on_runtime<F, T>(fut: F) -> anyhow::Result<T>
where
    F: std::future::Future<Output = anyhow::Result<T>> + Send + 'static,
    T: Send + 'static,
{
    runtime().spawn(fut).await?
}

/// Lleva las tramas que Rust quiere enviar al anillo hasta Dart.
#[derive(Default)]
pub(crate) struct SinkWriter {
    pub(crate) sink: Mutex<Option<StreamSink<Vec<u8>>>>,
}

impl SinkWriter {
    pub(crate) fn send(&self, data: Vec<u8>) {
        if let Some(sink) = self.sink.lock().unwrap().as_ref() {
            let _ = sink.add(data);
        }
    }
}

pub(crate) struct WriterHandle(pub(crate) Arc<SinkWriter>);

impl BleWriter for WriterHandle {
    fn write(&self, data: Vec<u8>) {
        self.0.send(data);
    }
}

/// Transporte propio para las operaciones que oura-core no expone (activar mediciones).
pub(crate) struct DartTransport {
    pub(crate) tx: broadcast::Sender<Vec<u8>>,
    pub(crate) writer: Arc<SinkWriter>,
}

#[async_trait]
impl Transport for DartTransport {
    async fn write(&self, data: &[u8]) -> oura_link::Result<()> {
        self.writer.send(data.to_vec());
        Ok(())
    }
    fn subscribe(&self) -> broadcast::Receiver<Vec<u8>> {
        self.tx.subscribe()
    }
}

pub(crate) struct ProgressSink(pub(crate) Arc<Mutex<Option<StreamSink<SyncProgress>>>>);

impl SyncProgressListener for ProgressSink {
    fn on_progress(&self, stage: String, bytes_left: u64, events_synced: u32) {
        if let Some(sink) = self.0.lock().unwrap().as_ref() {
            let _ = sink.add(SyncProgress {
                stage,
                bytes_left,
                events_synced,
            });
        }
    }
}

pub(crate) fn parse_key(hex: &str) -> anyhow::Result<[u8; 16]> {
    let hex = hex.trim();
    anyhow::ensure!(hex.len() == 32, "la clave debe tener 32 caracteres hex");
    let mut key = [0u8; 16];
    for (i, byte) in key.iter_mut().enumerate() {
        *byte = u8::from_str_radix(&hex[i * 2..i * 2 + 2], 16)?;
    }
    Ok(key)
}

/// Tiempo máximo para activar las mediciones; el anillo a veces no contesta.
pub(crate) const ENABLE_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(20);

pub(crate) async fn enable_inner(
    transport: DartTransport,
    key_hex: String,
) -> anyhow::Result<Vec<String>> {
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
}
