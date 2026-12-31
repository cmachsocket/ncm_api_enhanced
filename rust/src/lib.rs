use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use std::sync::OnceLock;

use ncm_api_rs::{
    create_client, ApiClient, ApiResponse, CryptoType, NcmError, Query, RequestOption,
};
use serde::Deserialize;
use serde_json::{json, Value};
use tokio::runtime::{Builder, Runtime};

mod dispatch;

static RUNTIME: OnceLock<Runtime> = OnceLock::new();
static CLIENT: OnceLock<ApiClient> = OnceLock::new();

fn runtime() -> &'static Runtime {
    RUNTIME.get_or_init(|| {
        Builder::new_multi_thread()
            .enable_all()
            .build()
            .expect("failed to build tokio runtime")
    })
}

fn client() -> ApiClient {
    CLIENT.get_or_init(|| create_client(None)).clone()
}

#[derive(Deserialize)]
struct Request {
    method: String,
    #[serde(default)]
    params: Option<Value>,
}

pub(crate) enum Outcome {
    Response(ApiResponse),
    Error(String),
}

pub(crate) fn finish(result: Result<ApiResponse, NcmError>) -> Outcome {
    match result {
        Ok(response) => Outcome::Response(response),
        Err(error) => match error {
            NcmError::Api { code, msg } => Outcome::Response(ApiResponse {
                status: 200,
                body: json!({ "code": code, "message": msg, "msg": msg }),
                cookie: Vec::new(),
            }),
            NcmError::AuthRequired(msg) => Outcome::Response(ApiResponse {
                status: 200,
                body: json!({ "code": 301, "message": msg, "msg": msg }),
                cookie: Vec::new(),
            }),
            NcmError::InvalidParam(msg) => Outcome::Response(ApiResponse {
                status: 200,
                body: json!({ "code": 400, "message": msg, "msg": msg }),
                cookie: Vec::new(),
            }),
            NcmError::RateLimited(msg) => Outcome::Response(ApiResponse {
                status: 200,
                body: json!({ "code": 503, "message": msg, "msg": msg }),
                cookie: Vec::new(),
            }),
            other => Outcome::Error(other.to_string()),
        },
    }
}

pub(crate) async fn song_url_v1(
    client: &ApiClient,
    query: &Query,
) -> Result<ApiResponse, NcmError> {
    let id = query.get_or("id", "0");
    let level = query.get_or("level", "standard");
    let mut data = json!({
        "ids": format!("[{id}]"),
        "level": level,
        "encodeType": "flac",
    });
    if level == "sky" {
        data["immerseType"] = json!("c51");
    }
    let options = RequestOption {
        crypto: CryptoType::Weapi,
        cookie: query.cookie.clone(),
        ua: query.ua.clone(),
        proxy: query.proxy.clone(),
        real_ip: query.real_ip.clone(),
        random_cn_ip: query.random_cn_ip,
        e_r: query.e_r,
        domain: query.domain.clone(),
        check_token: false,
    };
    client
        .request("/api/song/enhance/player/url/v1", data, options)
        .await
}

fn cookie_value(value: &Value) -> Option<String> {
    match value {
        Value::String(s) => Some(s.clone()),
        Value::Object(map) => Some(
            map.iter()
                .filter_map(|(key, val)| match val {
                    Value::Null => None,
                    Value::String(s) => Some(format!("{key}={s}")),
                    other => Some(format!("{key}={other}")),
                })
                .collect::<Vec<_>>()
                .join("; "),
        ),
        Value::Null => None,
        other => Some(other.to_string()),
    }
}

fn build_query(params: Option<Value>) -> Query {
    let mut query = Query::new();
    let Some(Value::Object(map)) = params else {
        return query;
    };

    let mut cookie: Option<String> = None;
    for (key, value) in map {
        if key == "cookie" {
            cookie = cookie_value(&value);
            continue;
        }
        match value {
            Value::Null => {}
            Value::String(s) => query = query.param(&key, &s),
            Value::Bool(b) => query = query.param(&key, if b { "true" } else { "false" }),
            Value::Number(n) => query = query.param(&key, &n.to_string()),
            other => query = query.param(&key, &other.to_string()),
        }
    }

    if let Some(cookie) = cookie {
        if !cookie.is_empty() {
            query = query.cookie(&cookie);
        }
    }
    query
}

fn encode_outcome(outcome: Outcome) -> String {
    match outcome {
        Outcome::Response(response) => {
            serde_json::to_string(&json!({ "ok": true, "result": response }))
                .unwrap_or_else(|_| "{\"ok\":false,\"error\":\"serialize failed\"}".to_string())
        }
        Outcome::Error(message) => serde_json::to_string(&json!({ "ok": false, "error": message }))
            .unwrap_or_else(|_| "{\"ok\":false,\"error\":\"serialize failed\"}".to_string()),
    }
}

async fn handle_request(payload: &str) -> Outcome {
    let request: Request = match serde_json::from_str(payload) {
        Ok(request) => request,
        Err(error) => return Outcome::Error(format!("invalid request: {error}")),
    };
    let query = build_query(request.params);
    let client = client();
    dispatch::dispatch(&client, &request.method, &query).await
}

/// Sends a JSON request and invokes `callback` with the allocated JSON response.
///
/// # Safety
/// `request` must be null or a valid NUL-terminated string. The response passed
/// to `callback` must be freed with [`ncm_api_free_string`].
#[no_mangle]
pub unsafe extern "C" fn ncm_api_call(
    request: *const c_char,
    callback: Option<extern "C" fn(*mut c_char)>,
) {
    let Some(callback) = callback else {
        return;
    };
    let payload = if request.is_null() {
        String::new()
    } else {
        unsafe { CStr::from_ptr(request) }
            .to_string_lossy()
            .into_owned()
    };

    runtime().spawn(async move {
        let response = encode_outcome(handle_request(&payload).await);
        let response = CString::new(response).unwrap_or_else(|_| {
            CString::new("{\"ok\":false,\"error\":\"response contained NUL\"}").unwrap()
        });
        callback(response.into_raw());
    });
}

/// Frees a response string produced by [`ncm_api_call`].
///
/// # Safety
/// `ptr` must be null or a pointer returned by [`ncm_api_call`] that has not
/// already been freed.
#[no_mangle]
pub unsafe extern "C" fn ncm_api_free_string(ptr: *mut c_char) {
    if !ptr.is_null() {
        unsafe {
            drop(CString::from_raw(ptr));
        }
    }
}
