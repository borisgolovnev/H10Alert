//
//  RecordingExportRangesViewController.swift
//  H10ECG
//
//  Created by Boris Golovnev on 14/11/2026.
//

import UIKit

class RecordingExportRangesViewController:UITableViewController
{
    
    @IBOutlet var cellEvents:UITableViewCell!
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
        if let revc = navigationController as? RecordingExportViewController {
            if revc.data.notes.count == 0 {
                cellEvents.selectionStyle = .none
                cellEvents.contentView.alpha = 0.5
            }
        }
    }
    
    override func shouldPerformSegue(withIdentifier identifier: String, sender: Any?) -> Bool {
        if let revc = navigationController as? RecordingExportViewController {
            if revc.data.notes.count == 0 && identifier == "rangeEvents" {
                return false
            }
        }
        return super.shouldPerformSegue(withIdentifier: identifier, sender: sender)
    }
    
    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        if let cell = sender as? UITableViewCell,
           let revc = navigationController as? RecordingExportViewController {
            let selectedRow = tableView.indexPath(for: cell)?.row ?? 0
            
            revc.eventsOnly = false
            if selectedRow == 0 {
                revc.setRangeForWholeRecording()
            } else if selectedRow == 1 {
                revc.setRangeForVisiblePart()
            } else if selectedRow == 2 {
                revc.setRangeForWholeRecording()
                revc.eventsOnly = true
            }
        }
    }
    
}
