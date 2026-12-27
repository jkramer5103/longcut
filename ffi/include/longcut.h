// C ABI of the Longcut core (ffi/src/lib.rs). Request and reply are UTF-8 JSON,
// the contract is in docs/ARCHITECTURE.md.
#pragma once
#include <stdint.h>
#include <stddef.h>

// `root` holds one folder per region with graph.bin and search.bin. 0 = error.
int64_t longcut_open(const char *root);
// Temporary road network in the shared cells format. Release with longcut_close.
int64_t longcut_open_cells(const uint8_t *bytes, size_t length);
// RD5 payload with the checksum trailer still attached.
int32_t longcut_valid_cell(const uint8_t *bytes, size_t length);
// From any thread. NULL for an unknown handle; otherwise release with longcut_free.
char *longcut_call(int64_t handle, const char *request);
void longcut_free(char *reply);
void longcut_close(int64_t handle);
