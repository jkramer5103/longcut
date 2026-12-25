use longcut_core::engine::Engine;
#[cfg(target_arch = "wasm32")]
use std::alloc::dealloc as raw_dealloc;
use std::{
    alloc::{Layout, alloc as raw_alloc, handle_alloc_error},
    slice,
    sync::OnceLock,
};

const MAX_NODES: usize = 1_500_000;
static ENGINE: OnceLock<Engine> = OnceLock::new();

fn engine() -> &'static Engine {
    ENGINE.get_or_init(|| Engine::new(MAX_NODES))
}

unsafe fn input<'a>(ptr: *const u8, len: usize) -> &'a [u8] {
    if len == 0 {
        &[]
    } else {
        unsafe { slice::from_raw_parts(ptr, len) }
    }
}

/// Reserviert einen Puffer im linearen Speicher für JavaScript.
#[unsafe(no_mangle)]
pub extern "C" fn alloc(len: usize) -> *mut u8 {
    let Ok(layout) = Layout::array::<u8>(len.max(1)) else {
        return std::ptr::null_mut();
    };
    let ptr = unsafe { raw_alloc(layout) };
    if ptr.is_null() {
        handle_alloc_error(layout);
    }
    ptr
}

/// Gibt einen mit `alloc` oder `call` reservierten Puffer frei.
#[cfg(target_arch = "wasm32")]
#[unsafe(no_mangle)]
pub unsafe extern "C" fn free(ptr: *mut u8, len: usize) {
    if !ptr.is_null() {
        // SAFETY: Der Aufrufer übergibt genau Zeiger und Länge eines ausgegebenen Puffers.
        if let Ok(layout) = Layout::array::<u8>(len.max(1)) {
            unsafe { raw_dealloc(ptr, layout) };
        }
    }
}

/// Prüft und lädt eine Region. Rückgabe 0 bei Erfolg, sonst -1.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn add_region(
    id_ptr: *const u8,
    id_len: usize,
    graph_ptr: *const u8,
    graph_len: usize,
    search_ptr: *const u8,
    search_len: usize,
) -> i32 {
    let Ok((id, graph, search)) = (|| {
        let id = std::str::from_utf8(unsafe { input(id_ptr, id_len) })?;
        Ok::<_, std::str::Utf8Error>((id, unsafe { input(graph_ptr, graph_len) }, unsafe {
            input(search_ptr, search_len)
        }))
    })() else {
        return -1;
    };
    engine().add_region(id, graph, search).map_or(-1, |_| 0)
}

/// Ruft die JSON-Schnittstelle auf. Rückgabe: Länge in den oberen 32, Zeiger in den unteren 32 Bit.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn call(req_ptr: *const u8, req_len: usize) -> u64 {
    let out = engine().call(unsafe { input(req_ptr, req_len) });
    let len = out.len();
    let ptr = alloc(len);
    if !ptr.is_null() {
        unsafe { std::ptr::copy_nonoverlapping(out.as_ptr(), ptr, len) };
    }
    let ptr = ptr as u32;
    let len = len as u32;
    ((len as u64) << 32) | ptr as u64
}
