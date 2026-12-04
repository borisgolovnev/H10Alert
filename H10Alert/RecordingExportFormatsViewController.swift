//
//  RecordingExportFormatsViewController.swift
//  H10ECG
//
//  Created by Boris Golovnev on 14/11/2026.
//

import UIKit

class RecordingExportFormatsViewController:UITableViewController
{
    let activity = UIActivityIndicatorView(style: .large)
    
    @IBAction func close() {
        self.navigationController?.dismiss(animated: true)
    }
    
    override func shouldPerformSegue(withIdentifier identifier: String, sender: Any?) -> Bool {
        if identifier == "toStreamsZIP" {
            exportZIP()
            return false
        }
        return true
    }
    
    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        if let cell = sender as? UITableViewCell,
           let revc = navigationController as? RecordingExportViewController {
            let selectedRow = tableView.indexPath(for: cell)?.row ?? 0
            if selectedRow == 0 {
                revc.format = .pdf
            } else if selectedRow == 1 {
                revc.format = .csv
            } else if selectedRow == 2 {
                revc.format = .zip
            }
        }
    }
    
    func showProgress() {
        tableView.isUserInteractionEnabled = false
        tableView.alpha = 0.5
        view.addSubview(activity)
        activity.startAnimating()
        if let zipCell = tableView.cellForRow(at: IndexPath(row: 2, section: 0)) {
            activity.center = view.convert(zipCell.center, from: tableView)
        }
    }
    
    func hideProgress() {
        tableView.isUserInteractionEnabled = true
        tableView.alpha = 1.0
        activity.removeFromSuperview()
    }
    
    func exportZIP() {
        
        if let revc = navigationController as? RecordingExportViewController,
           let data = revc.data {
            
            var coordError: NSError?
            var copyError: Error?
            let destinationPath = NSTemporaryDirectory().appending(data.documentName).appending(".zip")
            let destinationUrl = URL(fileURLWithPath: destinationPath)
            
            showProgress()
            NSFileCoordinator().coordinate(readingItemAt: data.documentUrl, options: [.forUploading], error: &coordError) { tempZip in
                do {
                    try? FileManager.default.removeItem(at: destinationUrl)
                    try FileManager.default.copyItem(at: tempZip, to: destinationUrl)
                    self.shareZip(destinationUrl)
                } catch { copyError = error }
            }
            if let e = coordError ?? copyError {
                print(e)
            }
            hideProgress()
        }
    }
    
    func shareZip(_ url:URL) {
        let sharer = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        self.present(sharer, animated: true)
    }
    
}
