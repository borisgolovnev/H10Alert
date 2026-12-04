//
//  RecordingExportStreamsViewController.swift
//  H10ECG
//
//  Created by Boris Golovnev on 14/11/2026.
//

import UIKit
import PolarBleSdk

class RecordingExportStreamCell:UITableViewCell
{
    @IBOutlet weak var lblTitle:UILabel!
    @IBOutlet weak var selEnabled:UISwitch!
    
    var index:Int = 0
    weak var vc:RecordingExportStreamsViewController? = nil
    
    @IBAction func handleSwitch() {
        if let vc = vc {
            vc.streams[index].enabled = selEnabled.isOn
            vc.checkSelection()
        }
    }
}


class RecordingExportStreamsViewController : UITableViewController
{
    @IBOutlet weak var btnSortByDevice:UIButton!
    @IBOutlet weak var btnSortByType:UIButton!
    @IBOutlet weak var btnSelectAllNone:UIButton!
    
    var streams:[(streamId:String, enabled:Bool)] = []
    var shouldSkip = false
    
    override func viewDidLoad() {
        if let revc = navigationController as? RecordingExportViewController {
            let streamIds = revc.data.sortedStreams()
            for i in 0..<streamIds.count {
                streams.append((streamIds[i], i == 0))
            }
        }
        
        btnSelectAllNone.setTitle("Select all", for: .normal)
        btnSelectAllNone.setTitle("Select none", for: .selected)
        
        shouldSkip = streams.count == 1
        if shouldSkip {
            performSegue(withIdentifier: "toRange", sender: nil)
        }
    }

    
    @IBAction func handleSortButton(_ sender:UIButton) {
        btnSortByType.isSelected = btnSortByType == sender
        btnSortByDevice.isSelected = btnSortByDevice == sender
        
        if sender == btnSortByType {
            streams = streams.sorted { stream1, stream2 in
                let type1 = stream1.streamId.polarDataType()
                let type2 = stream2.streamId.polarDataType()
                if type1 == type2 {
                    return stream1.streamId.polarDeviceId() < stream2.streamId.polarDeviceId()
                }
                if type1 == .ecg { //ecg goes first
                    return true
                }
                if type1 == .acc { //acc goes last
                    return false
                }
                if type1 == .ppg {
                    if type2 == .ecg { //ppg after ecg
                        return false
                    } else if type2 == .acc { //and before acc
                        return true
                    }
                }
                return false
            }
        } else if sender == btnSortByDevice {
            streams = streams.sorted { stream1, stream2 in
                let type1 = stream1.streamId.polarDataType()
                let type2 = stream2.streamId.polarDataType()
                if stream1.streamId.polarDeviceId() != stream2.streamId.polarDeviceId() {
                    return stream1.streamId.polarDeviceId() < stream2.streamId.polarDeviceId()
                }
                if type1 == .ecg { //ecg goes first
                    return true
                }
                if type1 == .acc { //acc goes last
                    return false
                }
                if type1 == .ppg {
                    if type2 == .ecg { //ppg after ecg
                        return false
                    } else if type2 == .acc { //and before acc
                        return true
                    }
                }
                return false
            }
        }

        tableView.reloadData()
    }
    
    @IBAction func handleSelectAllButton(_ sender:UIButton) {
        btnSelectAllNone.isSelected = !btnSelectAllNone.isSelected
        for i in streams.indices {
            streams[i].enabled = btnSelectAllNone.isSelected
        }

        tableView.reloadRows(at: tableView.indexPathsForVisibleRows!, with: .automatic)
        checkSelection()
    }
    
    func checkSelection() {
        for stream in streams {
            if stream.enabled {
                navigationItem.rightBarButtonItem?.isEnabled = true
                return
            }
        }
        navigationItem.rightBarButtonItem?.isEnabled = false
    }
    
    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        if let revc = navigationController as? RecordingExportViewController {
            revc.streamIds.removeAll()
            for i in streams.indices {
                if streams[i].enabled {
                    revc.streamIds.append(streams[i].streamId)
                }
            }
        }
    }
    
    
    override func numberOfSections(in tableView: UITableView) -> Int {
        1
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        streams.count
    }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell:RecordingExportStreamCell
        if let dequeued = tableView.dequeueReusableCell(withIdentifier: "streamCell", for: indexPath) as? RecordingExportStreamCell {
            cell = dequeued
        } else {
            cell = RecordingExportStreamCell()
        }
        cell.lblTitle.text = streams[indexPath.row].streamId
        cell.selEnabled.isOn = streams[indexPath.row].enabled
        cell.index = indexPath.row
        cell.vc = self
        return cell
    }
}
