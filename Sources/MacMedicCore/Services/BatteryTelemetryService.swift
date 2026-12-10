import Foundation
import IOKit
import IOKit.ps

public final class BatteryTelemetryService {
    public init() {}

    public func sample() -> BatteryVitals {
        let ioregDict = readAppleSmartBatteryDictionary()
        let iopsDict = readIOPSPowerSourceDictionary()
        return Self.parseAppleSmartBattery(ioregDict: ioregDict, iopsDict: iopsDict)
    }

    public static func parseAppleSmartBattery(
        ioregDict: [String: Any]?,
        iopsDict: [String: Any]?
    ) -> BatteryVitals {
        let hasIOreg = !(ioregDict?.isEmpty ?? true)
        let hasIOPS = !(iopsDict?.isEmpty ?? true)

        guard hasIOreg || hasIOPS else {
            return BatteryVitals(
                isPresent: false,
                isTelemetryRestricted: true,
                chargePercent: 0,
                healthPercent: 100.0,
                cycleCount: 0,
                condition: "Unavailable"
            )
        }

        let reg = ioregDict ?? [:]
        let ps = iopsDict ?? [:]

        let designmAh = intValue(reg["DesignCapacity"]) ?? 0

        // Critical Apple Silicon rule: MaxCapacity in AppleSmartBattery is 100 (%) on M1-M4,
        // while real mAh max capacity is in AppleRawMaxCapacity or NominalChargeCapacity.
        let rawMaxCandidate = intValue(reg["AppleRawMaxCapacity"])
            ?? intValue(reg["NominalChargeCapacity"])
            ?? {
                if let mc = intValue(reg["MaxCapacity"]), mc > 500 {
                    return mc
                }
                return 0
            }()

        let healthPct: Double
        if rawMaxCandidate > 500 && designmAh > 500 {
            healthPct = min(105.0, max(10.0, (Double(rawMaxCandidate) / Double(designmAh)) * 100.0))
        } else {
            healthPct = 100.0
        }

        let chargePct: Int
        if let psCur = intValue(ps[kIOPSCurrentCapacityKey as String]),
           let psMax = intValue(ps[kIOPSMaxCapacityKey as String]),
           psMax > 0 {
            chargePct = min(100, max(0, Int(round((Double(psCur) / Double(psMax)) * 100.0))))
        } else if let regCur = intValue(reg["CurrentCapacity"]),
                  let regMax = intValue(reg["MaxCapacity"]),
                  regMax > 0 {
            if regMax == 100 {
                chargePct = min(100, max(0, regCur))
            } else {
                chargePct = min(100, max(0, Int(round((Double(regCur) / Double(regMax)) * 100.0))))
            }
        } else if let rawCur = intValue(reg["AppleRawCurrentCapacity"]), rawMaxCandidate > 0 {
            chargePct = min(100, max(0, Int(round((Double(rawCur) / Double(rawMaxCandidate)) * 100.0))))
        } else {
            chargePct = 0
        }

        let cycles = intValue(reg["CycleCount"]) ?? 0
        let voltageMv = intValue(reg["Voltage"]) ?? 0

        let amperageMa: Int
        if let inst = int64Value(reg["InstantAmperage"]) {
            amperageMa = Int(clamping: inst)
        } else if let amp = int64Value(reg["Amperage"]) {
            amperageMa = Int(clamping: amp)
        } else {
            amperageMa = 0
        }

        var watts = (Double(amperageMa) * Double(voltageMv)) / 1_000_000.0
        if abs(watts) > 250.0 || watts.isNaN || watts.isInfinite {
            watts = 0
        }

        var tempC: Double?
        if let rawTemp = intValue(reg["Temperature"]), rawTemp > 500 && rawTemp < 8500 {
            tempC = Double(rawTemp) / 100.0
        }

        let isCharging = (ps[kIOPSIsChargingKey as String] as? Bool)
            ?? (reg["IsCharging"] as? Bool)
            ?? false
        let psPowerState = ps[kIOPSPowerSourceStateKey as String] as? String
        let externalConnected = (reg["ExternalConnected"] as? Bool)
            ?? (psPowerState.map { $0 == kIOPSACPowerValue })
            ?? isCharging

        var timeRem: Int?
        if let psEmpty = intValue(ps[kIOPSTimeToEmptyKey as String]), psEmpty > 0, !externalConnected {
            timeRem = psEmpty
        } else if let psFull = intValue(ps[kIOPSTimeToFullChargeKey as String]), psFull > 0, isCharging {
            timeRem = psFull
        } else if let avgEmpty = intValue(reg["AvgTimeToEmpty"]), avgEmpty > 0 && avgEmpty < 6000 {
            timeRem = avgEmpty
        }

        let condition: String
        if let psCond = ps[kIOPSBatteryHealthConditionKey as String] as? String, !psCond.isEmpty {
            condition = psCond
        } else if healthPct < 80.0 {
            condition = "Service Recommended"
        } else {
            condition = "Normal"
        }

        return BatteryVitals(
            isPresent: true,
            isTelemetryRestricted: false,
            chargePercent: chargePct,
            healthPercent: healthPct,
            cycleCount: cycles,
            designCapacitymAh: designmAh,
            currentMaxCapacitymAh: rawMaxCandidate,
            voltageMillivolts: voltageMv,
            amperageMilliamps: amperageMa,
            wattage: watts,
            temperatureCelsius: tempC,
            isCharging: isCharging,
            isPluggedIn: externalConnected,
            timeRemainingMinutes: timeRem,
            condition: condition
        )
    }

    private func readAppleSmartBatteryDictionary() -> [String: Any]? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }

        var props: Unmanaged<CFMutableDictionary>?
        let kr = IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0)
        guard kr == KERN_SUCCESS, let dict = props?.takeRetainedValue() as? [String: Any] else {
            return nil
        }
        return dict
    }

    private func readIOPSPowerSourceDictionary() -> [String: Any]? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else {
            return nil
        }
        for source in list {
            if let desc = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any] {
                return desc
            }
        }
        return nil
    }

    private static func intValue(_ any: Any?) -> Int? {
        if let i = any as? Int { return i }
        if let n = any as? NSNumber { return n.intValue }
        return nil
    }

    private static func int64Value(_ any: Any?) -> Int64? {
        if let i = any as? Int64 { return i }
        if let i = any as? Int { return Int64(i) }
        if let n = any as? NSNumber { return n.int64Value }
        return nil
    }
}
