import Foundation
import IOKit
import IOKit.serial

private let ch340Vendor = 0x1A86
private let ch340Product = 0x7523

/// Paths of the serial ports whose USB chip matches the board's.
public func findBoardPorts() -> [String] {
    var services: io_iterator_t = 0
    let matching = IOServiceMatching(kIOSerialBSDServiceValue)
    guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &services) == KERN_SUCCESS else { return [] }
    defer { IOObjectRelease(services) }

    var paths: [String] = []
    while case let service = IOIteratorNext(services), service != 0 {
        defer { IOObjectRelease(service) }
        if usbNumber("idVendor", of: service) == ch340Vendor,
           usbNumber("idProduct", of: service) == ch340Product,
           let path = IORegistryEntryCreateCFProperty(service, kIOCalloutDeviceKey as CFString, nil, 0)?
               .takeRetainedValue() as? String {
            paths.append(path)
        }
    }
    return paths.sorted()
}

private func usbNumber(_ key: String, of service: io_object_t) -> Int? {
    let options = IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
    return IORegistryEntrySearchCFProperty(service, kIOServicePlane, key as CFString, nil, options) as? Int
}
