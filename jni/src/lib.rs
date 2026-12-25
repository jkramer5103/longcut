//! JNI-Hülle für `io.github.norobb.longcut.core.Native`. Der Vertrag steht in docs/ARCHITECTURE.md.

use jni::JNIEnv;
use jni::objects::{JByteArray, JClass, JString};
use jni::sys::{jbyteArray, jlong};
use longcut_core::engine::Engine;

/// Mehr Knoten schafft das Handy nicht in vertretbarer Zeit; dann hilft der Server.
const MAX_NODES: usize = 1_500_000;

#[unsafe(no_mangle)]
pub extern "system" fn Java_io_github_norobb_longcut_core_Native_open(mut env: JNIEnv, _: JClass, root: JString) -> jlong {
    let Ok(root) = env.get_string(&root) else { return 0 };
    let root = String::from(root).into();
    match std::panic::catch_unwind(|| Engine::open(root, MAX_NODES)) {
        Ok(e) => Box::into_raw(Box::new(e)) as jlong,
        Err(_) => 0,
    }
}

#[unsafe(no_mangle)]
pub extern "system" fn Java_io_github_norobb_longcut_core_Native_call(env: JNIEnv, _: JClass, handle: jlong, req: JByteArray) -> jbyteArray {
    let null = std::ptr::null_mut();
    if handle == 0 {
        return null;
    }
    // SAFETY: `handle` stammt aus `open` und wird erst durch `close` ungültig.
    let engine = unsafe { &*(handle as *const Engine) };
    let Ok(req) = env.convert_byte_array(&req) else { return null };
    env.byte_array_from_slice(&engine.call(&req)).map_or(null, |a| a.into_raw())
}

#[unsafe(no_mangle)]
pub extern "system" fn Java_io_github_norobb_longcut_core_Native_close(_: JNIEnv, _: JClass, handle: jlong) {
    if handle != 0 {
        // SAFETY: gegenseitig zu `open`; die App ruft danach nichts mehr mit diesem Handle auf.
        drop(unsafe { Box::from_raw(handle as *mut Engine) });
    }
}
