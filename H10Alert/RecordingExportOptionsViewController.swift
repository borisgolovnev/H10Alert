//
//  RecordingExportOptionsViewController.swift
//  H10ECG
//
//  Created by Boris Golovnev on 14/11/2026.
//

import UIKit
import PolarBleSdk

class RecordingExportOptionsViewController : UITableViewController, ECGExporterDelegate
{
    
    @IBOutlet weak var selEvents:UISwitch!
    @IBOutlet weak var cellEvents:UITableViewCell!
    @IBOutlet weak var selRRIntervals:UISwitch!
    @IBOutlet weak var cellRRIntervals:UITableViewCell!
    @IBOutlet weak var selAccelerometerPose:UISwitch!
    @IBOutlet weak var cellAccelerometerPose:UITableViewCell!
    
    @IBOutlet weak var lblStatus:UILabel!
    @IBOutlet weak var progress:UIProgressView!
    @IBOutlet weak var btnStart:UIButton!
    
    var exporter:ECGDataExporter? = nil
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
        let ud = UserDefaults.standard
        selEvents.isOn = ud.bool(forKey: UserDefaults.Keys.exportOptionEvents)
        selRRIntervals.isOn = ud.bool(forKey: UserDefaults.Keys.exportOptionRRs)
        selAccelerometerPose.isOn = ud.bool(forKey: UserDefaults.Keys.exportOptionAccelerometerPoses)
        
        updateFeatureAvailability()
        makeExporter()
    }
    
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        
        if let exporter = exporter {
            exporter.shouldCancel = true
        }
    }
    
    func updateFeatureAvailability() {
        guard let revc = navigationController as? RecordingExportViewController else { return }
        
        if revc.format != .pdf {
            selRRIntervals.isOn = false
            selRRIntervals.isEnabled = false
            cellRRIntervals.contentView.alpha = 0.5
            
            selEvents.isOn = false
            selEvents.isEnabled = false
            cellEvents.contentView.alpha = 0.5
            
            selAccelerometerPose.isOn = false
            selAccelerometerPose.isEnabled = false
            cellAccelerometerPose.contentView.alpha = 0.5
        } else {
            if revc.data.notes.count == 0 {
                selEvents.isOn = false
                selEvents.isEnabled = false
                cellEvents.contentView.alpha = 0.5
            }
            //when no accelerometer, remove accelerometer option
            if revc.streamIds.first(where: {$0.polarDataType() == .acc}) == nil {
                selAccelerometerPose.isOn = false
                selAccelerometerPose.isEnabled = false
                cellAccelerometerPose.contentView.alpha = 0.5
            }
            //when no ecg remove PT option
            if revc.streamIds.first(where: {$0.polarDataType() == .ecg}) == nil {
                selRRIntervals.isOn = false
                selRRIntervals.isEnabled = false
                cellRRIntervals.contentView.alpha = 0.5
            }
        }
    }
    
    func makeExporter() {
        guard let revc = navigationController as? RecordingExportViewController else { return }
        
        if revc.streamIds.count == 1 {
            let streamId = revc.streamIds.first!
            let dataType = streamId.polarDataType()
            
            if revc.format == .csv {
                if dataType == .ecg {
                    exporter = ECGDataExporterCSV(data: revc.data, streamId: streamId)
                } else if dataType == .ppg {
                    exporter = PPGDataExporterCSV(data: revc.data, streamId: streamId)
                } else if dataType == .acc {
                    exporter = ACCDataExporterCSV(data: revc.data, streamId: streamId)
                }
            } else if revc.format == .pdf {
                if dataType == .ecg {
                    exporter = ECGDataExporterPDF(data: revc.data, streamId: streamId)
                } else if dataType == .ppg {
                    exporter = PPGDataExporterPDF(data: revc.data, streamId: streamId)
                } else if dataType == .acc {
                    exporter = ACCDataExporterPDF(data: revc.data, streamId: streamId)
                }
            } else {
                exporter = ECGDataExporterGIF(data: revc.data, streamId: streamId)
            }
        } else {
            if revc.format == .csv {
                let e = MultiDataExporterCSV(data: revc.data, streamIds: revc.streamIds)
                exporter = e
            } else if revc.format == .pdf {
                let e = MultiDataExporterPDF(data: revc.data, streamIds: revc.streamIds)
                exporter = e
            }
        }
        
        if let exporter = exporter {
            exporter.withNotes = selEvents.isOn
            exporter.notesOnly = revc.eventsOnly
            exporter.analysis = revc.analysis
            exporter.range = revc.range
            
            lblStatus.text = exporter.exportInfo
        }
    }
    
    @IBAction func startExport() {
        guard let revc = navigationController as? RecordingExportViewController else { return }
        
        self.isModalInPresentation = true
        
        if let multiExporterPDF = exporter as? MultiDataExporterPDF {
            multiExporterPDF.accelerometerStyle = selAccelerometerPose.isOn ? .motionAndPose : .xyz
        }
        
        let ud = UserDefaults.standard
        ud.set(selEvents.isOn, forKey: UserDefaults.Keys.exportOptionEvents)
        ud.set(selRRIntervals.isOn, forKey: UserDefaults.Keys.exportOptionRRs)
        ud.set(selAccelerometerPose.isOn, forKey: UserDefaults.Keys.exportOptionAccelerometerPoses)
        
        btnStart.isEnabled = false
        
        if revc.format == .pdf && selRRIntervals.isOn && revc.analysis == nil {
            analyse()
            return
        }
        
        lblStatus.text = "Exporting..."
        guard let exporter = exporter else { return }
        exporter.delegate = self
        exporter.analysis = revc.analysis
        exporter.startExport()
    }
    
    
    @IBAction func analyse() {
        guard let revc = navigationController as? RecordingExportViewController,
                let ecgStreamId = revc.data.ecgDataStreamId() else { return }
        
        lblStatus.text = "Finding R-R intervals..."
        DispatchQueue.global(qos: .userInitiated).async {
            let result = ECGAnalyser.analyze(data: revc.data, streamId: ecgStreamId) { progress in
                DispatchQueue.main.async {
                    self.progress.progress = progress
                }
            }
            revc.analysis = result
            DispatchQueue.main.async {
                self.startExport()
            }
        }
    }
    
    
    
    
    func dataExporterDidFinish(dataUrl: URL?) {
        DispatchQueue.main.async {
            if let exporter = self.exporter, let resultURL = exporter.outputURL {
                self.lblStatus.text = "Done!"
                let sharer = UIActivityViewController(activityItems: [resultURL], applicationActivities: nil)
                self.present(sharer, animated: true)
            }
            self.btnStart.isEnabled = true
            RecordingExportViewController.didExport = true
            self.isModalInPresentation = false
        }
    }
    
    func dataExporterIsExporting(progress: Double) {
        DispatchQueue.main.async {
            self.progress.progress = Float(progress)
        }
    }
    
}
