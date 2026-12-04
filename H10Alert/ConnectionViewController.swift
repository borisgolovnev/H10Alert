//
//  ConnectionViewController.swift
//  H10ECG
//
//  Created by Boris Golovnev on 05/04/2021.
//

import UIKit
import PolarBleSdk

class ConnectionViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    
    static var deviceModes: [String: [PolarDeviceDataType]] = {
        if let stored = UserDefaults.standard.dictionary(forKey: UserDefaults.Keys.lastConnectedStreams) as? [String: [String]] {
            return stored.mapValues { $0.compactMap(PolarDeviceDataType.init(storageKey:)) }
        }
        return [:]
    }()
    
    @IBOutlet weak var tableView:UITableView!
    @IBOutlet weak var lblCurrentDevice:UILabel!
    
    override func viewDidLoad() {
        
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        PolarApiWrapper.shared().searchForDevices() {
            self.tableView.reloadData()
        }
        
        NotificationCenter.default.addObserver(self, selector: #selector(self.deviceChanged), name: PolarNotification.deviceChanged, object: nil)
    }
    
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        PolarApiWrapper.shared().stopSearch()
        NotificationCenter.default.removeObserver(self)
    }
    
    @objc private func deviceChanged(notification: NSNotification){
        if let device = notification.object as? PolarDeviceInfo {
            lblCurrentDevice.text = device.name
        } else {
            lblCurrentDevice.text = "None"
        }
        
        for cell in tableView.visibleCells {
            (cell as! DeviceCell).spinner.stopAnimating()
        }
    }
    
    
    
    
    
    func numberOfSections(in tableView: UITableView) -> Int {
        1
    }
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        PolarApiWrapper.shared().deviceList.count
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let item = PolarApiWrapper.shared().deviceList[indexPath.row]
        
        let cell = tableView.dequeueReusableCell(withIdentifier: "deviceCell") as! DeviceCell
        cell.title.text = item.name
        cell.rssi.text = String(item.rssi)
        cell.spinner.stopAnimating()
        
        return cell
    }
    
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        let item = PolarApiWrapper.shared().deviceList[indexPath.row]
        
        let alertViewController = UIAlertController(title: "Select data stream", message: nil, preferredStyle: .alert)
        if item.name.starts(with: "Polar H10") {
            alertViewController.addAction(UIAlertAction(title: "ECG", style: .default, handler: { action in
                ConnectionViewController.deviceModes[item.deviceId] = [.ecg]
                let cell = tableView.cellForRow(at: indexPath) as! DeviceCell
                self.startConnecting(to: item, from: cell)
            }))
            alertViewController.addAction(UIAlertAction(title: "Accelerometer", style: .default, handler: { action in
                ConnectionViewController.deviceModes[item.deviceId] = [.acc]
                let cell = tableView.cellForRow(at: indexPath) as! DeviceCell
                self.startConnecting(to: item, from: cell)
            }))
            alertViewController.addAction(UIAlertAction(title: "Both", style: .default, handler: { action in
                ConnectionViewController.deviceModes[item.deviceId] = [.ecg, .acc]
                let cell = tableView.cellForRow(at: indexPath) as! DeviceCell
                self.startConnecting(to: item, from: cell)
            }))
        } else if item.name.starts(with: "Polar Sense") {
            alertViewController.addAction(UIAlertAction(title: "PPG", style: .default, handler: { action in
                ConnectionViewController.deviceModes[item.deviceId] = [.ppg]
                let cell = tableView.cellForRow(at: indexPath) as! DeviceCell
                self.startConnecting(to: item, from: cell)
            }))
            alertViewController.addAction(UIAlertAction(title: "Accelerometer", style: .default, handler: { action in
                ConnectionViewController.deviceModes[item.deviceId] = [.acc]
                let cell = tableView.cellForRow(at: indexPath) as! DeviceCell
                self.startConnecting(to: item, from: cell)
            }))
            alertViewController.addAction(UIAlertAction(title: "Both", style: .default, handler: { action in
                ConnectionViewController.deviceModes[item.deviceId] = [.ppg, .acc]
                let cell = tableView.cellForRow(at: indexPath) as! DeviceCell
                self.startConnecting(to: item, from: cell)
            }))
        }
        
        self.present(alertViewController, animated: true, completion: nil)
    }
    
    func startConnecting(to device:PolarDeviceInfo, from cell:DeviceCell) {
        cell.spinner.startAnimating()
        PolarApiWrapper.shared().select(device: device)
        let encoded = ConnectionViewController.deviceModes.mapValues { $0.map(\.storageKey) }
        UserDefaults.standard.set(encoded, forKey: UserDefaults.Keys.lastConnectedStreams)
    }
}
