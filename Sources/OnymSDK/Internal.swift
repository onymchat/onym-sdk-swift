import COnymFFI
import Foundation

// FFI call-shape adapters. The C ABI is uniform:
//
//   bool fn(...inputs..., out_buffer*..., char **out_error) -> success
//
// On `false`, *out_error owns a CString we must free via
// onym_string_free. On `true`, each out_buffer owns bytes we must
// free via onym_byte_buffer_free after copying into Swift-managed
// storage.

@inline(__always)
@usableFromInline
internal func ffiCall(
    _ body: (UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>) -> Bool
) throws {
    var err: UnsafeMutablePointer<CChar>? = nil
    let ok = body(&err)
    if !ok {
        let message: String
        if let err = err {
            message = String(cString: err)
            onym_string_free(err)
        } else {
            message = "unknown FFI error (out_error unset)"
        }
        throw OnymError(message: message)
    }
}

@inline(__always)
@usableFromInline
internal func ffiBuffer(
    _ body: (UnsafeMutablePointer<onym_byte_buffer_t>,
             UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>) -> Bool
) throws -> Data {
    var buf = onym_byte_buffer_t(ptr: nil, len: 0)
    try ffiCall { err in body(&buf, err) }
    return drain(&buf)
}

@inline(__always)
@usableFromInline
internal func ffiTwoBuffers(
    _ body: (UnsafeMutablePointer<onym_byte_buffer_t>,
             UnsafeMutablePointer<onym_byte_buffer_t>,
             UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>) -> Bool
) throws -> (Data, Data) {
    var a = onym_byte_buffer_t(ptr: nil, len: 0)
    var b = onym_byte_buffer_t(ptr: nil, len: 0)
    try ffiCall { err in body(&a, &b, err) }
    return (drain(&a), drain(&b))
}

/// Copy a C-allocated buffer into Swift-managed `Data`, then free
/// the C side. Returns empty `Data` if the FFI signalled success
/// without populating the buffer (shouldn't happen for valid
/// callers but defensive).
@usableFromInline
internal func drain(_ buf: inout onym_byte_buffer_t) -> Data {
    guard let ptr = buf.ptr, buf.len > 0 else {
        // Free the empty buffer in case the FFI allocated a
        // zero-length sentinel.
        onym_byte_buffer_free(buf)
        return Data()
    }
    let copy = Data(bytes: ptr, count: buf.len)
    onym_byte_buffer_free(buf)
    return copy
}

// Data → C input parameter helpers. `withUnsafeBytes` gives us a
// raw pointer + count we can hand to the FFI without copying.

@inline(__always)
@usableFromInline
internal func withInput<R>(
    _ data: Data,
    _ body: (UnsafePointer<UInt8>, Int) throws -> R
) rethrows -> R {
    try data.withUnsafeBytes { rawBuf in
        let base = rawBuf.bindMemory(to: UInt8.self).baseAddress
        // For an empty Data, baseAddress is nil; substitute a valid
        // dangling pointer so the FFI's null-check fires correctly
        // when len > 0, but len == 0 + ptr-nil is a legitimate
        // "no input" pattern (used by anarchy_prove_update's
        // {NULL, 0} sentinel for "reuse old roster").
        return try body(base ?? UnsafePointer(bitPattern: 0x1)!, rawBuf.count)
    }
}

@inline(__always)
@usableFromInline
internal func withOptionalInput<R>(
    _ data: Data?,
    _ body: (UnsafePointer<UInt8>?, Int) throws -> R
) rethrows -> R {
    if let data = data {
        return try data.withUnsafeBytes { rawBuf in
            let base = rawBuf.bindMemory(to: UInt8.self).baseAddress
            return try body(base, rawBuf.count)
        }
    } else {
        return try body(nil, 0)
    }
}
