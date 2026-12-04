//! Transport abstraction over the ring's BLE link.
//!
//! The protocol is request/response with asynchronous notifications. [`Transport`]
//! captures just what the client needs — write a request, and subscribe to the
//! stream of inbound frames — so the higher layers can be exercised with a mock
//! in tests while [`crate::ble`] provides the real `btleplug` implementation.

use std::time::Duration;

use async_trait::async_trait;
use tokio::sync::broadcast;

use crate::error::Result;

/// A bidirectional link to a ring.
#[async_trait]
pub trait Transport: Send + Sync {
    /// Write a raw request frame to the ring's write characteristic.
    async fn write(&self, data: &[u8]) -> Result<()>;

    /// Subscribe to inbound notification frames (raw bytes, one per notification).
    fn subscribe(&self) -> broadcast::Receiver<Vec<u8>>;
}

/// Write `request` and collect notification frames until the link is quiet for
/// `quiet` (i.e. no new frame arrives within that window). This matches the
/// ring's behaviour of emitting one or more notifications per request with no
/// explicit terminator on most commands.
pub async fn transact<T>(transport: &T, request: &[u8], quiet: Duration) -> Result<Vec<Vec<u8>>>
where
    T: Transport + ?Sized,
{
    transact_until(transport, request, quiet, |_| false).await
}

/// Like [`transact`], but returns as soon as a frame satisfying `is_terminal`
/// arrives, instead of always waiting out the quiet window after the last frame.
///
/// Most ring commands have a well-known response (the official app proceeds the
/// moment it sees it), so terminating on it saves the full `quiet` window per
/// request — which dominates the handshake/setup phase otherwise. The quiet
/// window remains as the fallback for unexpected responses or a dead link.
/// PATCH: tiempo máximo total de una petición: 20 ventanas de silencio,
/// al menos 30 s (1,5 s → 30 s por comando; 6 s → 120 s por lote de eventos).
fn hard_limit(quiet: Duration) -> Duration {
    (quiet * 20).max(Duration::from_secs(30))
}

pub async fn transact_until<T, F>(
    transport: &T,
    request: &[u8],
    quiet: Duration,
    mut is_terminal: F,
) -> Result<Vec<Vec<u8>>>
where
    T: Transport + ?Sized,
    F: FnMut(&[u8]) -> bool,
{
    let mut rx = transport.subscribe();
    // Drop any backlog so we only observe responses to *this* request.
    while rx.try_recv().is_ok() {}

    transport.write(request).await?;

    // PATCH: límite total por petición. Sin él, un anillo que no para de enviar
    // notificaciones que no terminan la respuesta (cada una reinicia la ventana de
    // silencio) deja la petición esperando para siempre.
    let deadline = tokio::time::Instant::now() + hard_limit(quiet);
    let mut frames = Vec::new();
    loop {
        let now = tokio::time::Instant::now();
        if now >= deadline {
            tracing::warn!(frames = frames.len(), "request hit its hard deadline");
            break;
        }
        let wait = quiet.min(deadline - now);
        match tokio::time::timeout(wait, rx.recv()).await {
            Ok(Ok(frame)) => {
                let done = is_terminal(&frame);
                frames.push(frame);
                if done {
                    break;
                }
            }
            Ok(Err(broadcast::error::RecvError::Lagged(_))) => continue,
            // Channel closed or quiet window elapsed: we're done collecting.
            _ => break,
        }
    }
    Ok(frames)
}

#[cfg(test)]
mod deadline_tests {
    use super::*;

    /// Un transporte que, tras cada escritura, manda una notificación cada 10 ms
    /// para siempre, sin nunca la respuesta esperada.
    struct Chatty {
        tx: broadcast::Sender<Vec<u8>>,
    }

    #[async_trait]
    impl Transport for Chatty {
        async fn write(&self, _data: &[u8]) -> Result<()> {
            let tx = self.tx.clone();
            tokio::spawn(async move {
                loop {
                    tokio::time::sleep(Duration::from_millis(10)).await;
                    if tx.send(vec![0x99]).is_err() {
                        break;
                    }
                }
            });
            Ok(())
        }
        fn subscribe(&self) -> broadcast::Receiver<Vec<u8>> {
            self.tx.subscribe()
        }
    }

    #[tokio::test(start_paused = true)]
    async fn a_request_ends_even_if_the_ring_never_stops_talking() {
        // PATCH: antes esto no terminaba nunca.
        let (tx, _) = broadcast::channel(1024);
        let t = Chatty { tx };
        let started = tokio::time::Instant::now();
        let frames = transact_until(&t, &[0x01], Duration::from_millis(1500), |_| false)
            .await
            .unwrap();
        assert!(!frames.is_empty());
        let took = started.elapsed();
        assert!(took >= Duration::from_secs(30) && took < Duration::from_secs(31), "{took:?}");
    }
}

#[cfg(test)]
pub(crate) mod mock {
    //! A scripted transport for unit tests: maps request hex prefixes to canned
    //! response frames.
    use super::*;
    use std::collections::HashMap;
    use std::sync::Mutex;

    pub struct MockTransport {
        tx: broadcast::Sender<Vec<u8>>,
        responses: Mutex<HashMap<String, Vec<Vec<u8>>>>,
        writes: Mutex<Vec<Vec<u8>>>,
    }

    impl MockTransport {
        pub fn new() -> Self {
            let (tx, _) = broadcast::channel(64);
            Self {
                tx,
                responses: Mutex::new(HashMap::new()),
                writes: Mutex::new(Vec::new()),
            }
        }

        /// Register canned responses keyed by the request's full hex.
        pub fn on(&self, request_hex: &str, responses: &[&str]) {
            self.responses.lock().unwrap().insert(
                request_hex.to_string(),
                responses.iter().map(|h| hex::decode(h).unwrap()).collect(),
            );
        }

        pub fn writes(&self) -> Vec<Vec<u8>> {
            self.writes.lock().unwrap().clone()
        }
    }

    #[async_trait]
    impl Transport for MockTransport {
        async fn write(&self, data: &[u8]) -> Result<()> {
            self.writes.lock().unwrap().push(data.to_vec());
            let key = hex::encode(data);
            if let Some(frames) = self.responses.lock().unwrap().get(&key) {
                for f in frames {
                    let _ = self.tx.send(f.clone());
                }
            }
            Ok(())
        }

        fn subscribe(&self) -> broadcast::Receiver<Vec<u8>> {
            self.tx.subscribe()
        }
    }
}
