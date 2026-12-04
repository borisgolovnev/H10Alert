//
//  Extensions.swift
//  H10ECG
//
//  Created by Boris Golovnev on 05/04/2021.
//

import Foundation

import HealthKit
import UIKit
import PolarBleSdk

extension String {
    func matches(_ regex: String) -> Bool {
        return self.range(of: regex, options: .regularExpression, range: nil, locale: nil) != nil
    }
    func polarDataType() -> PolarDeviceDataType {
        if hasSuffix("ppg") {
            return .ppg
        } else if hasSuffix("ecg") {
            return .ecg
        } else if hasSuffix("acc") {
            return .acc
        }
        return .ecg
    }
    func polarDeviceId() -> String {
        String(prefix(8))
    }
    func polarDeviceName() -> String {
        return polarDeviceId()
    }
}

extension URL {
    
    static func documentsDirectory() -> URL {
        let paths = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)
        let documentsDirectory = paths[0]
        return documentsDirectory
    }
    
    static func documentURL(_ name:String) -> URL {
        let documents = self.documentsDirectory()
        let file = documents.appendingPathComponent(name)
        return file
    }
}

extension UserDefaults {
    struct Keys {
        static let lastConnectedId = "lastConnected"
        static let lastConnectedStreams = "lastConnectedStreams"
        
        static let autoConnect = "autoConnect"
        static let autoSave = "autoSave"
        static let clearOnLiveOpen = "clearOnLiveOpen"
        static let saveHRToHealthKit = "HealthKitWriteHR"
        static let retransmitHeartRate = "RetransmitHeartRate"
        
        static let showRR = "showRR"
        static let showHR = "showHR"
        
        static let lastUsedMMS = "lastUsedMMS"
        static let lastUsedMMMV = "lastUsedMMMV"
        
        static let exportOptionEvents = "exportOptionEvents"
        static let exportOptionRRs = "exportOptionRRs"
        static let exportOptionAccelerometerPoses = "exportOptionAccelerometerPoses"
    }
    
    class func setDefaultDefaults() {
        let ud = UserDefaults.standard
        let allKeys = ud.dictionaryRepresentation().keys
        if !allKeys.contains(Keys.autoSave) {
            ud.set(true, forKey: Keys.autoSave)
        }
        if !allKeys.contains(Keys.autoConnect) {
            ud.set(true, forKey: Keys.autoConnect)
        }
        if !allKeys.contains(Keys.showHR) && !allKeys.contains(Keys.showRR) {
            ud.set(true, forKey: Keys.showRR)
        }
        if !allKeys.contains(Keys.lastUsedMMS) {
            ud.set(25.0, forKey: Keys.lastUsedMMS)
        }
        if !allKeys.contains(Keys.lastUsedMMMV) {
            ud.set(10.0, forKey: Keys.lastUsedMMMV)
        }
        //...
        ud.synchronize()
    }
}

extension UILabel {
    class func standardLabel(withText text:String = "") -> UILabel {
        let label = UILabel()
        label.numberOfLines = 0
        label.textColor = .label
        label.font = UIFont(name: "Menlo-Bold", size: 12)
        label.text = text
        label.sizeToFit()
        return label
    }
}

extension UIApplication {
    class func appString() -> String {
        let bundleVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        return "H10Alert (" + bundleVersion + ")"
    }
}


extension PolarDeviceDataType {
    
    var stride:Int {
        switch self {
        case .ecg: return 1
        case .acc: return 3
        case .ppg: return 4
        default: return 1
        }
    }
    var storageKey: String {
        switch self {
        case .ecg: return "ecg"
        case .acc: return "acc"
        case .ppg: return "ppg"
        case .ppi: return "ppi"
        case .gyro: return "gyro"
        case .magnetometer: return "magnetometer"
        case .hr: return "hr"
        case .temperature: return "temperature"
        }
    }

    init?(storageKey: String) {
        guard let match = Self.allCases.first(where: { $0.storageKey == storageKey }) else {
            return nil
        }
        self = match
    }
}


extension UIColor {
    static var ecgColor:UIColor { UIColor(red: 1.0, green: 0.5, blue: 0.0, alpha: 1.0) }
    static var ppgColor:UIColor { UIColor(red: 0.0, green: 0.5, blue: 1.0, alpha: 1.0) }
    static var accColor:UIColor { UIColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1.0) }
    static var accCombinedColor:UIColor { UIColor(red: 0.2, green: 0.2, blue: 0.5, alpha: 1.0) }
}
