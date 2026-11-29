import Darwin
import Foundation

/// A point-in-time snapshot of the current process physical memory footprint.
public struct MemorySnapshot: Sendable, Equatable {
    public let residentBytes: UInt64

    public init(residentBytes: UInt64) {
        self.residentBytes = residentBytes
    }

    /// Physical memory footprint in megabytes (MiB).
    public var residentMB: Double {
        Double(residentBytes) / (1024.0 * 1024.0)
    }

    /// Human-readable representation (e.g. `"48.2 MB"` or `"1.12 GB"`).
    public var formatted: String {
        let mb = residentMB
        if mb >= 1024.0 {
            return String(format: "%.2f GB", mb / 1024.0)
        }
        return String(format: "%.1f MB", mb)
    }
}

/// Lightweight process memory reader using Mach `TASK_VM_INFO` (`phys_footprint`).
public enum MemoryMonitor {
    public static func currentFootprint() -> MemorySnapshot {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.stride / MemoryLayout<integer_t>.stride
        )

        let result: kern_return_t = withUnsafeMutablePointer(to: &info) { infoPtr in
            infoPtr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                task_info(
                    mach_task_self_,
                    task_flavor_t(TASK_VM_INFO),
                    intPtr,
                    &count
                )
            }
        }

        guard result == KERN_SUCCESS else {
            return MemorySnapshot(residentBytes: 0)
        }
        return MemorySnapshot(residentBytes: info.phys_footprint)
    }
}
