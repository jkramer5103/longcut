//! Ergänzt das Handy: lange Strecken rechnen und Regionspakete ausliefern.
//! Es wird nichts protokolliert und nichts gespeichert, weder Standorte noch Adressen.

use axum::body::Bytes;
use axum::extract::{DefaultBodyLimit, State};
use axum::http::{HeaderValue, StatusCode, header};
use axum::response::{IntoResponse, Response};
use axum::routing::{get, post};
use axum::{Router, serve};
use std::sync::Arc;
use tokio::sync::Semaphore;
use tower_http::services::ServeDir;
use tower_http::set_header::SetResponseHeaderLayer;
use umweg_core::engine::Engine;

struct App {
    engine: Engine,
    /// So viele Berechnungen gleichzeitig; weitere bekommen sofort 503 statt zu warten.
    slots: Arc<Semaphore>,
}

fn env(key: &str, default: &str) -> String {
    std::env::var(key).unwrap_or_else(|_| default.into())
}

fn router(app: Arc<App>, files: String, web: String) -> Router {
    Router::new()
        .route("/v1/call", post(call))
        .route("/v1/health", get(|| async { "ok" }))
        .nest_service("/v1/regions", ServeDir::new(files))
        .fallback_service(ServeDir::new(web))
        .layer(DefaultBodyLimit::max(4096))
        .layer(SetResponseHeaderLayer::overriding(header::X_CONTENT_TYPE_OPTIONS, HeaderValue::from_static("nosniff")))
        .layer(SetResponseHeaderLayer::overriding(header::REFERRER_POLICY, HeaderValue::from_static("no-referrer")))
        .with_state(app)
}

async fn call(State(app): State<Arc<App>>, body: Bytes) -> Response {
    // Nach außen nur die Berechnung: Führung und Verwaltung haben Zustand und bleiben auf dem Handy.
    let method = serde_json::from_slice::<serde_json::Value>(&body).ok().and_then(|v| v["m"].as_str().map(String::from));
    if !matches!(method.as_deref(), Some("route" | "round" | "regions")) {
        return StatusCode::BAD_REQUEST.into_response();
    }
    let Ok(slot) = app.slots.clone().try_acquire_owned() else {
        return (StatusCode::SERVICE_UNAVAILABLE, [(header::RETRY_AFTER, "3")]).into_response();
    };
    let out = tokio::task::spawn_blocking(move || {
        let _slot = slot;
        app.engine.call(&body)
    });
    match out.await {
        Ok(b) => ([(header::CONTENT_TYPE, "application/json"), (header::CACHE_CONTROL, "no-store")], b).into_response(),
        Err(_) => StatusCode::INTERNAL_SERVER_ERROR.into_response(),
    }
}

#[tokio::main]
async fn main() -> std::io::Result<()> {
    let app = Arc::new(App {
        engine: Engine::open(env("UMWEG_GRAPHS", "/data/graphs").into(), 12_000_000),
        slots: Arc::new(Semaphore::new(2)),
    });
    let listener = tokio::net::TcpListener::bind(env("UMWEG_LISTEN", "127.0.0.1:8790")).await?;
    let stop = async {
        let mut term = tokio::signal::unix::signal(tokio::signal::unix::SignalKind::terminate()).expect("Signal");
        term.recv().await;
    };
    serve(listener, router(app, env("UMWEG_FILES", "/data/regions"), env("UMWEG_WEB", "/data/web"))).with_graceful_shutdown(stop).await
}

#[cfg(test)]
mod tests {
    use super::*;
    use axum::body::Body;
    use axum::http::Request;
    use tower::ServiceExt;

    fn app() -> Router {
        let engine = Engine::open("/nonexistent".into(), 1000);
        router(Arc::new(App { engine, slots: Arc::new(Semaphore::new(1)) }), "/nonexistent".into(), "/nonexistent".into())
    }
    async fn status(body: String) -> StatusCode {
        app().oneshot(Request::post("/v1/call").body(Body::from(body)).unwrap()).await.unwrap().status()
    }

    #[tokio::test]
    async fn only_routing_is_public() {
        assert_eq!(status(r#"{"m":"route","p":{"from":[1,1],"to":[2,2]}}"#.into()).await, StatusCode::OK);
        for m in ["reload", "nav_start", "nav_fix", "search", ""] {
            assert_eq!(status(format!(r#"{{"m":"{m}"}}"#)).await, StatusCode::BAD_REQUEST);
        }
        assert_eq!(status("kein json".into()).await, StatusCode::BAD_REQUEST);
        assert_eq!(status(format!(r#"{{"m":"route","p":"{}"}}"#, "x".repeat(5000))).await, StatusCode::PAYLOAD_TOO_LARGE);
    }
}
