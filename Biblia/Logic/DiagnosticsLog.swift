import Foundation
import QuartzCore
import os

/// Diagnóstico 100 % local: tiempos de transición, consulta y renderizado, más memoria residente.
/// No usa red ni servicios externos; los datos viven solo en memoria (buffer circular).
final class DiagnosticsLog {
    struct Entry: Identifiable {
        let id = UUID()
        let date: Date
        let label: String
        let milliseconds: Double
        let detail: String
    }

    static let shared = DiagnosticsLog()

    private let lock = NSLock()
    private var buffer: [Entry] = []
    private var pendingStarts: [String: CFTimeInterval] = [:]
    private let capacity = 200
    private let logger = Logger(subsystem: "com.abrahamlegravera.biblia", category: "diagnostics")

    private init() {}

    func record(_ label: String, milliseconds: Double, detail: String = "") {
        let entry = Entry(date: Date(), label: label, milliseconds: milliseconds, detail: detail)
        lock.lock()
        buffer.append(entry)
        if buffer.count > capacity {
            buffer.removeFirst(buffer.count - capacity)
        }
        lock.unlock()
        logger.debug("\(label, privacy: .public): \(milliseconds, format: .fixed(precision: 1)) ms \(detail, privacy: .public)")
    }

    /// Mide un bloque síncrono.
    @discardableResult
    func measure<T>(_ label: String, detail: String = "", _ work: () throws -> T) rethrows -> T {
        let start = CACurrentMediaTime()
        defer { record(label, milliseconds: (CACurrentMediaTime() - start) * 1000, detail: detail) }
        return try work()
    }

    /// Marca el inicio de una transición que termina en otro punto del código (por ejemplo, otra clase).
    func begin(_ key: String) {
        lock.lock()
        pendingStarts[key] = CACurrentMediaTime()
        lock.unlock()
    }

    /// Cierra una transición iniciada con `begin`. Si no hay inicio pendiente, no registra nada.
    func end(_ key: String, label: String? = nil, detail: String = "") {
        lock.lock()
        let start = pendingStarts.removeValue(forKey: key)
        lock.unlock()
        guard let start = start else { return }
        record(label ?? key, milliseconds: (CACurrentMediaTime() - start) * 1000, detail: detail)
    }

    /// Entradas más recientes primero.
    var entries: [Entry] {
        lock.lock()
        defer { lock.unlock() }
        return buffer.reversed()
    }

    func clear() {
        lock.lock()
        buffer.removeAll()
        pendingStarts.removeAll()
        lock.unlock()
    }

    func exportText() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        var lines: [String] = ["BIBLIA · diagnóstico local"]
        if let mem = Self.memoryFootprintMB() {
            lines.append(String(format: "Memoria residente: %.1f MB", mem))
        }
        for entry in entries.reversed() {
            let detail = entry.detail.isEmpty ? "" : " · \(entry.detail)"
            lines.append("\(formatter.string(from: entry.date))  \(entry.label)  \(String(format: "%.1f", entry.milliseconds)) ms\(detail)")
        }
        return lines.joined(separator: "\n")
    }

    /// Memoria física usada por el proceso, en MB (nil si el sistema no la entrega).
    static func memoryFootprintMB() -> Double? {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size) / 4
        let result = withUnsafeMutablePointer(to: &info) { pointer -> kern_return_t in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), rebound, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return Double(info.phys_footprint) / 1_048_576
    }
}
