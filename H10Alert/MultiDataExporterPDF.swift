//
//  MultiDataExporterPDF.swift
//  H10ECG
//
//  Created by Boris Golovnev on 02/10/2026.
//

import UIKit
import CoreGraphics
import PolarBleSdk

class MultiDataExporterPDF: ECGDataExporter {
    
    override var filename:String {
        let dateString = ECGDataExporter.df.string(from: date)
        return "Rec " + dateString + ".pdf"
    }
    
    var dataStreams:[String] = []
    var accelerometerStyle:AccelerometerDisplayStyle = .xyz
    
    var ctx:CGContext!
    
    let PDF_POINT_MM = 0.352777778
    let PDF_MARGIN_MM = 12.0
    let STRIPE_HEIGHT_MAX_MM = 40
    let STRIPE_SPACING_MM = 5
    
    let mms:Double = UserDefaults.standard.double(forKey: UserDefaults.Keys.lastUsedMMS)
    let mmmv:Double = UserDefaults.standard.double(forKey: UserDefaults.Keys.lastUsedMMMV)
    
    let dcf = DateComponentsFormatter()
    
    let attrHeaders: [NSAttributedString.Key : Any] = [.font: UIFont(name: "Menlo-Bold", size: 11)!, .foregroundColor: UIColor.black]
    let attrSubheaders: [NSAttributedString.Key : Any] = [.font: UIFont(name: "Menlo-Bold", size: 9)!, .foregroundColor: UIColor.darkGray]
    let attrInfo: [NSAttributedString.Key : Any] = [.font: UIFont(name: "Menlo-Regular", size: 9)!, .foregroundColor: UIColor.black]
    let attrTimestamps: [NSAttributedString.Key : Any] = [.font: UIFont(name: "Menlo-Regular", size: 8)!, .foregroundColor: UIColor.black]
    let attrRrs: [NSAttributedString.Key : Any] = [.font: UIFont(name: "Menlo-Regular", size: 7)!, .foregroundColor: UIColor.gray]
    
    var contentRect = CGRect.zero
    var paperRect = CGRect.zero
    var samplesPerStripe = 0
    var trailingSamplesPerStripe = 0
    var totalSamplesPerStripe = 0
    var stripesPerPage = 0
    var stripeHeight = 0
    var firstPageStripeHeight = 0
    
    var numPages = 0
    var pagesWritten = 0
    var samplesWritten = 0
    
    var strHeader1:NSMutableAttributedString!
    var strHeader2:NSMutableAttributedString!
    var strHeader3:NSMutableAttributedString!
    var strHeader4:NSMutableAttributedString!
    var strHeader5:NSMutableAttributedString!
    var strHeader6:NSMutableAttributedString!
    var headerHeight:CGFloat = 50.0
    
    var notes = [Int:NSMutableAttributedString]()
    
    let ppgLeadIn = 640
    let ppgScale = 0.004
    
    init(data: ECGData, streamIds:[String]) {
        super.init(data: data, streamId: streamIds.first!)
        dataStreams = streamIds
        
        dcf.allowedUnits = [.hour, .minute, .second]
        
        let bestPaper = UIPrintPaper.bestPaper(forPageSize: CGSize.zero, withPapersFrom: [])
        paperRect = CGRect(x: 0, y: 0, width: bestPaper.paperSize.height, height: bestPaper.paperSize.width)
        contentRect = CGRect(x:PDF_MARGIN_MM, y:PDF_MARGIN_MM,
                             width: paperRect.width * PDF_POINT_MM - 2.0 * PDF_MARGIN_MM,
                             height: paperRect.height * PDF_POINT_MM - 2.0 * PDF_MARGIN_MM)
        let evenWidth = floor(contentRect.width / 10.0) * 10.0 + PDF_POINT_MM / 4.0
        contentRect.origin.x = PDF_MARGIN_MM + (contentRect.width - evenWidth) / 2.0
        contentRect.size.width = evenWidth
        
        let samplesPerMm = data.samplesPerSecond(of: dataStream) / mms
        let timeScale = mms / 25.0
        let maxStripeDuration = 10.001 / timeScale
        let maxSamplesPerOneStripe = Int(maxStripeDuration * data.samplesPerSecond(of: dataStream))
        totalSamplesPerStripe = Int(contentRect.width * samplesPerMm)
        if totalSamplesPerStripe > maxSamplesPerOneStripe {
            trailingSamplesPerStripe = totalSamplesPerStripe - maxSamplesPerOneStripe
            samplesPerStripe = maxSamplesPerOneStripe
        } else {
            samplesPerStripe = totalSamplesPerStripe
        }
        
        //putting all streams on every page, one stripe per page
        stripeHeight = (Int(contentRect.height) - STRIPE_SPACING_MM * (dataStreams.count - 1)) / dataStreams.count
        stripeHeight = min(STRIPE_HEIGHT_MAX_MM, stripeHeight)
        firstPageStripeHeight = (Int(contentRect.height - headerHeight) - STRIPE_SPACING_MM * (dataStreams.count - 1)) / dataStreams.count
        firstPageStripeHeight = min(STRIPE_HEIGHT_MAX_MM, firstPageStripeHeight)
        stripesPerPage = 1
    }
    
    override func updateParams() {
        super.updateParams()
        
        let samplesPerPage = samplesPerStripe * 1
        var sampleCount = range.count
        numPages = 0
        while sampleCount > 0 {
            numPages += 1
            sampleCount -= samplesPerPage
        }
        
        let recordingDate = ECGDataExporter.dfFull.string(from: date)
        let durationSeconds = round(CGFloat(range.count) / data.samplesPerSecond(of: dataStream))
        let durationString = dcf.string(from:durationSeconds) ?? "0"
        var numPages = String(numPages) + (numPages > 1 ? " pages" : " page")
        exportInfo = numPages
        
        if let analysis = analysis {
            var numRRs = analysis.waves.filter{$0.type == .r}.count
            if numRRs > 0 { numRRs -= 1 }
            numPages.append(" ")
            numPages.append(String(numRRs))
            numPages.append((numRRs > 1 ? " RR intervals" : " RR interval"))
        }
        
        dcf.unitsStyle = .full
        
        strHeader1 = NSMutableAttributedString(string: "Recording from Polar fitness trackers", attributes: attrHeaders)
        strHeader2 = NSMutableAttributedString(string: UIApplication.appString(), attributes: attrSubheaders)
        strHeader3 = NSMutableAttributedString(string: "Starts on: " + recordingDate + "\n", attributes: attrInfo)
        strHeader4 = NSMutableAttributedString(string: String(format: "Duration: %@", durationString), attributes: attrInfo)
        strHeader5 = NSMutableAttributedString(string: String(format: "%d mm/s, %d mm/mV, %.03f Hz", Int(mms), Int(mmmv), data.samplesPerSecond(of: dataStream)), attributes: attrInfo)
        strHeader6 = NSMutableAttributedString(string: numPages, attributes: attrInfo)
        
        dcf.unitsStyle = .abbreviated
        
        notes.removeAll()
        for (noteTimestamp, noteString) in data.notes {
            let sampleNumber = data.getSampleNumberAt(timestamp:noteTimestamp, in: dataStream)
            if range.contains(sampleNumber) {
                notes[sampleNumber - range.startIndex] = NSMutableAttributedString(string:"*" + noteString, attributes:attrTimestamps)
            }
        }
    }
    
    override func doExport() {
        super.doExport()
        guard let outputURL else {return}
        
        samplesWritten = 0
        pagesWritten = 0
        
        ctx = CGContext(outputURL as CFURL, mediaBox: &paperRect, nil)
        if notesOnly {
            var prevTimestamp = -100
            for ts in notes.keys.sorted() {
                if ts - prevTimestamp < samplesPerStripe { continue }
                _ = addPage(aroundSample: ts)
                prevTimestamp = ts;
            }
        } else {
            while addPage() {}
        }
        ctx.closePDF()
        
        if !shouldCancel {
            if !notesOnly {
                assert(numPages == pagesWritten)
            }
            delegate?.dataExporterDidFinish(dataUrl: outputURL)
        }
    }
    
    func addPage(aroundSample:Int = -1) -> Bool {
        if shouldCancel {
            return false
        }
        
        let firstPage = pagesWritten == 0
        let margin = PDF_MARGIN_MM / PDF_POINT_MM
        ctx.beginPDFPage(nil)
        ctx.translateBy(x: margin, y: margin)
        
        if firstPage {
            ctx.saveGState()
            ctx.translateBy(x: 0, y: contentRect.height / PDF_POINT_MM - PDF_MARGIN_MM / PDF_POINT_MM) //topLeft
            ctx.textPosition = CGPoint(x: 0, y: 0)
            CTLineDraw(CTLineCreateWithAttributedString(strHeader1), ctx)
            ctx.textPosition = CGPoint(x: 0, y: -13)
            CTLineDraw(CTLineCreateWithAttributedString(strHeader2), ctx)
            ctx.textPosition = CGPoint(x: 0, y: -30)
            CTLineDraw(CTLineCreateWithAttributedString(strHeader3), ctx)
            ctx.textPosition = CGPoint(x: 0, y: -42)
            CTLineDraw(CTLineCreateWithAttributedString(strHeader4), ctx)
            ctx.textPosition = CGPoint(x: 0, y: -54)
            CTLineDraw(CTLineCreateWithAttributedString(strHeader5), ctx)
            if !notesOnly {
                ctx.textPosition = CGPoint(x: 0, y: -72)
                CTLineDraw(CTLineCreateWithAttributedString(strHeader6), ctx)
            }
            ctx.restoreGState()
        }
        
        let lineTop = contentRect.height - (firstPage ? headerHeight : 0)
        ctx.saveGState()
        ctx.translateBy(x: 0, y: lineTop / PDF_POINT_MM)
        ctx.scaleBy(x: 1.0, y: -1.0)
        
        var stripeStart = samplesWritten
        var stripeEnd = samplesWritten + samplesPerStripe
        if (aroundSample >= 0) {
            var pageStart = aroundSample - samplesPerStripe / 2
            pageStart = max(0, pageStart)
            stripeStart = pageStart
            stripeEnd = stripeStart + samplesPerStripe
        }
        
        if stripeEnd >= dataSlice.count {
            stripeEnd = dataSlice.count - 1
        }
        
        let realWidth = drawStripe(from: stripeStart, to: stripeEnd)
        samplesWritten = stripeEnd
        ctx.restoreGState()
        
        let showHr = UserDefaults.standard.bool(forKey: UserDefaults.Keys.showHR)
        let showRr = UserDefaults.standard.bool(forKey: UserDefaults.Keys.showRR)
        
        if showHr || showRr {
            if let analysis = analysis {
                let RsThisStripe = analysis.waves.filter{$0.type == .r && $0.globalOffset >= stripeStart && $0.globalOffset < stripeEnd}
                if RsThisStripe.count > 1 {
                    for i in 1..<RsThisStripe.count {
                        let RRsamples = RsThisStripe[i].globalOffset - RsThisStripe[i - 1].globalOffset
                        let RRms = Int((Double(RRsamples) / data.samplesPerSecond(of: dataStream)) * 1000)
                        let HR = Int(60000.0 / Double(RRms))
                        let sampleOffset = (RsThisStripe[i - 1].globalOffset + RsThisStripe[i].globalOffset)/2
                        let labelString = NSMutableAttributedString(string:"\(showHr ? HR : RRms)", attributes:attrRrs)
                        
                        let labelRelativePos = Double(sampleOffset - stripeStart) / Double(stripeEnd - stripeStart)
                        let textLine = CTLineCreateWithAttributedString(labelString)
                        let lineOffset = realWidth * labelRelativePos
                        
                        ctx.saveGState()
                        ctx.translateBy(x: lineOffset, y: lineTop / PDF_POINT_MM - 20)
                        ctx.textPosition = CGPoint(x: -4, y: 0)
                        CTLineDraw(textLine, ctx)
                        ctx.restoreGState()
                    }
                }
            }
        }
        
        
        if withNotes {
            let notesThisStripe = notes.filter{ key, value in key >= stripeStart && key < stripeEnd }
            for (noteSample, noteText) in notesThisStripe {
                let noteRelativePos = Double(noteSample - stripeStart) / Double(stripeEnd - stripeStart)
                let textLine = CTLineCreateWithAttributedString(noteText)
                let lineWidth = CTLineGetBoundsWithOptions(textLine, .excludeTypographicLeading).width
                var lineOffset = realWidth * noteRelativePos
                let lineRight = lineOffset + lineWidth
                if lineRight > realWidth {
                    lineOffset -= lineRight - realWidth
                }
                
                ctx.saveGState()
                ctx.translateBy(x: lineOffset, y: lineTop / PDF_POINT_MM - 10)
                ctx.textPosition = CGPoint(x: 0, y: 2)
                CTLineDraw(textLine, ctx)
                ctx.restoreGState()
            }
        }
        
        //timestamps
        ctx.saveGState()
        ctx.translateBy(x: 0, y: lineTop / PDF_POINT_MM)
        ctx.textPosition = CGPoint(x: 0, y: 2)
        
        let stripeStartDate = date.addingTimeInterval(Double(stripeStart) / data.samplesPerSecond(of: dataStream))
        let stripeTime = ECGDataExporter.dfFull.string(from: stripeStartDate)
        let ts = NSMutableAttributedString(string: stripeTime, attributes: attrTimestamps)
        CTLineDraw(CTLineCreateWithAttributedString(ts), ctx)
        ctx.restoreGState()
        
        ctx.endPDFPage()
        pagesWritten += 1
        
        let progress = Double(samplesWritten) / Double(range.count - 1)
        delegate?.dataExporterIsExporting(progress: progress)
        
        return samplesWritten < (dataSlice.count - 1) //skipping up to 500 samples at the end
    }
    
    func drawStripe(from:Int, to:Int) -> Double {
        
        var result = 0.0
        
        //graph
        var mainFrom = from + range.lowerBound
        var mainTo = to + range.lowerBound
        var trailingFrom = mainTo
        var trailingTo = min(range.upperBound, to + range.lowerBound + trailingSamplesPerStripe)
        var leadingFrom = max(0, mainFrom - ppgLeadIn)
        var leadingTo = mainFrom
        
        let dataType:PolarDeviceDataType = dataStream.polarDataType()
        let dataStride = dataType.stride
        
        mainFrom -= mainFrom % dataStride
        mainTo -= mainTo % dataStride
        trailingFrom -= trailingFrom % dataStride
        trailingTo -= trailingTo % dataStride
        leadingFrom -= leadingFrom % dataStride
        leadingTo -= leadingTo % dataStride
        
        let values = data.getData(of: dataStream, from:mainFrom, to: mainTo)
        let trailingValues = data.getData(of:dataStream, from: trailingFrom, to: trailingTo)
        let leadingValues = dataStream.polarDataType() == .ppg ? data.getData(of:dataStream, from:leadingFrom, to:leadingTo) : []
        
        result = doDrawData(dataType: dataType, values: values, trailingValues: trailingValues, leadingValues: leadingValues)
        
        for extraDataStream in dataStreams {
            if extraDataStream == dataStream { continue }
            
            var extraMainFrom = data.estimatedSampleOffset(in: extraDataStream, forOffset: mainFrom, of: dataStream) ?? 0
            var extraMainTo = data.estimatedSampleOffset(in: extraDataStream, forOffset: mainTo, of: dataStream) ?? 0
            var extraTrailingFrom = data.estimatedSampleOffset(in: extraDataStream, forOffset: trailingFrom, of: dataStream) ?? 0
            var extraTrailingTo = data.estimatedSampleOffset(in: extraDataStream, forOffset: trailingTo, of: dataStream) ?? 0
            var extraLeadingFrom = data.estimatedSampleOffset(in: extraDataStream, forOffset: leadingFrom, of: dataStream) ?? 0
            var extraLeadingTo = data.estimatedSampleOffset(in: extraDataStream, forOffset: leadingTo, of: dataStream) ?? 0
           
            let extraDataType:PolarDeviceDataType = extraDataStream.polarDataType()
            let extraDataStride = extraDataType.stride
            extraMainFrom -= extraMainFrom % extraDataStride
            extraMainTo -= extraMainTo % extraDataStride
            extraTrailingFrom -= extraTrailingFrom % extraDataStride
            extraTrailingTo -= extraTrailingTo % extraDataStride
            extraLeadingFrom -= extraLeadingFrom % extraDataStride
            extraLeadingTo -= extraLeadingTo % extraDataStride
            
            
            let extraValues = data.getData(of: extraDataStream, from:extraMainFrom, to: extraMainTo)
            let extraTrailingValues = data.getData(of:extraDataStream, from: extraTrailingFrom, to: extraTrailingTo)
            let extraLeadingValues = data.getData(of: extraDataStream, from: extraLeadingFrom, to: extraLeadingTo)
            
            //print ("drawing extra ", extraDataStream, " for page ", pagesWritten)
            ctx.translateBy(x: 0, y: CGFloat((pagesWritten == 0 ? firstPageStripeHeight : stripeHeight) + STRIPE_SPACING_MM) / PDF_POINT_MM)
            _ = doDrawData(dataType: extraDataType, values: extraValues, trailingValues: extraTrailingValues, leadingValues: extraLeadingValues)
        }
            
        return result
    }
    
    
    func doDrawData(dataType:PolarDeviceDataType, values:[Int32], trailingValues:[Int32], leadingValues:[Int32] = []) -> CGFloat {
        let color:UIColor
        switch dataType {
        case .ecg:
            color = .ecgColor
        case .ppg:
            color = .ppgColor
        default:
            color = .accColor
        }
        let mmInPoints = 1.0 / PDF_POINT_MM
        let stripeRect = CGRect(x: 0, y: 0,
                                width: contentRect.width / PDF_POINT_MM,
                                height: CGFloat(pagesWritten == 0 ? firstPageStripeHeight : stripeHeight) / PDF_POINT_MM + PDF_POINT_MM / 4.0)
        
        //grid
        let mmPath = gridPathForScaleUnit(unit: mmInPoints, inRect: stripeRect)
        ctx.addPath(mmPath.cgPath)
        ctx.setLineWidth(0.25)
        ctx.setStrokeColor(color.withAlphaComponent(0.25).cgColor)
        ctx.strokePath()

        let fivemmPath = gridPathForScaleUnit(unit: 5 * mmInPoints, inRect: stripeRect)
        ctx.addPath(fivemmPath.cgPath)
        ctx.setLineWidth(0.5)
        ctx.setStrokeColor(color.withAlphaComponent(0.5).cgColor)
        ctx.strokePath()
        
        let cmPath = gridPathForScaleUnit(unit: 10 * mmInPoints, inRect: stripeRect)
        ctx.addPath(cmPath.cgPath)
        ctx.setStrokeColor(color.withAlphaComponent(1.0).cgColor)
        ctx.strokePath()
        
        switch dataType {
        case .ppg:
            return drawPpgSeries(values, trailingValues, leadingValues, in: stripeRect)
        case .acc:
            if accelerometerStyle == .xyz {
                return drawAccSeries(values, trailingValues, in: stripeRect)
            } else {
                return drawAccWithPoses(values, trailingValues, in: stripeRect)
            }
        default:
            return drawEcgSeries(values, trailingValues, in: stripeRect)
        }
    }
    
    func drawEcgSeries(_ values:[Int32], _ trailingValues:[Int32], in stripeRect:CGRect) -> CGFloat {
        var result = 0.0
        
        ctx.saveGState()
        if values.count > 0 {
            var clippedRect = stripeRect
            if values.count < totalSamplesPerStripe {
                clippedRect.size.width *= Double(values.count) / Double(totalSamplesPerStripe)
            }
            result = clippedRect.size.width
            
            ctx.clip(to: [stripeRect])
            
            let seriesPath = pathForSeries(series: values, inRect: clippedRect)
            ctx.addPath(seriesPath.cgPath)
            ctx.setStrokeColor(lineColor.cgColor)
            ctx.setLineWidth(lineWidth)
            ctx.setLineJoin(.round)
            ctx.setLineCap(.round)
            ctx.strokePath()
            
            if trailingValues.count > 0 {
                var trailingRect = stripeRect
                trailingRect.size.width *= Double(trailingValues.count) / Double(totalSamplesPerStripe)
                trailingRect.origin.x = clippedRect.maxX
                
                let trailingSeriesPath = pathForSeries(series: trailingValues, inRect: trailingRect)
                ctx.addPath(trailingSeriesPath.cgPath)
                ctx.setStrokeColor(trailingLineColor.cgColor)
                ctx.strokePath()
            }
        }
        ctx.restoreGState()
        
        return result
    }
    
    func drawPpgSeries(_ values:[Int32], _ trailingValues:[Int32], _ leadingValues:[Int32], in stripeRect:CGRect) -> CGFloat {
        var result = 0.0
        
        ctx.saveGState()
        
        let allValues = leadingValues + values + trailingValues
        let frames = allValues.count / 4
        let mainFrames = values.count / 4
        let alpha = 0.05
        let skip = leadingValues.count / 4
        
        var ppgValues = [Int32]()
        var trailingPpgValues = [Int32]()
        var baseline = 0.0
        
        for f in 0..<frames {
            let i = f * 4
            let ambient = Double(allValues[i + 3])
            let x = (Double(allValues[i]) + Double(allValues[i + 1]) + Double(allValues[i + 2])) / 3 + ambient
            
            if f == 0 { baseline = x }
            baseline += alpha * (x - baseline)
            
            
            if f >= skip {
                let v = (x - baseline).rounded()
                let filtered = Int32(clamping: Int(max(-2e9, min(2e9, v))))
                if f - skip <= mainFrames {
                    ppgValues.append(filtered)
                } else {
                    trailingPpgValues.append(filtered)
                }
            }
        }
        
        if ppgValues.count > 0 {
            var clippedRect = stripeRect
            if values.count < totalSamplesPerStripe / 4 {
                clippedRect.size.width *= Double(ppgValues.count) / Double(totalSamplesPerStripe / 4)
            }
            result = clippedRect.size.width
            
            ctx.clip(to: [stripeRect])
            
            let seriesPath = pathForSeries(series: ppgValues, inRect: clippedRect, overrideYScale: ppgScale)
            ctx.addPath(seriesPath.cgPath)
            ctx.setStrokeColor(lineColor.cgColor)
            ctx.setLineWidth(lineWidth)
            ctx.setLineJoin(.round)
            ctx.setLineCap(.round)
            ctx.strokePath()
            
            if trailingPpgValues.count > 0 {
                var trailingRect = stripeRect
                trailingRect.size.width *= Double(trailingPpgValues.count) / Double(totalSamplesPerStripe / 4)
                trailingRect.origin.x = clippedRect.maxX
                
                let trailingSeriesPath = pathForSeries(series: trailingPpgValues, inRect: trailingRect, overrideYScale: ppgScale)
                ctx.addPath(trailingSeriesPath.cgPath)
                ctx.setStrokeColor(trailingLineColor.cgColor)
                ctx.strokePath()
            }
        }
        ctx.restoreGState()
        
        return result
    }
    
    func drawAccSeries(_ values:[Int32], _ trailingValues:[Int32], in stripeRect:CGRect) -> CGFloat {
        var result = 0.0
        
        var accXValues = [Int32]()
        var accYValues = [Int32]()
        var accZValues = [Int32]()
        for i in stride(from: 0, to: values.count, by: 3) {
            accXValues.append(values[i + 0])
            accYValues.append(values[i + 1])
            accZValues.append(values[i + 2])
        }
        
        var trailingAccXValues = [Int32]()
        var trailingAccYValues = [Int32]()
        var trailingAccZValues = [Int32]()
        for i in stride(from: 0, to: trailingValues.count, by: 3) {
            trailingAccXValues.append(trailingValues[i + 0])
            trailingAccYValues.append(trailingValues[i + 1])
            trailingAccZValues.append(trailingValues[i + 2])
        }
        
        ctx.saveGState()
        if accXValues.count > 0 {
            var clippedRect = stripeRect
            if accXValues.count < totalSamplesPerStripe / 3 {
                clippedRect.size.width *= Double(accXValues.count) / Double(totalSamplesPerStripe / 3)
            }
            result = clippedRect.size.width
            
            ctx.clip(to: [stripeRect])
            
            let accelerometerOffset = 0.0
            let accelerometerScale = 0.02
            
            let seriesXPath = pathForSeries(series: accXValues, inRect: clippedRect, overrideYScale: accelerometerScale, extraYOffset: accelerometerOffset)
            ctx.addPath(seriesXPath.cgPath)
            ctx.setStrokeColor(UIColor.red.cgColor)
            ctx.setLineWidth(0.8)
            ctx.setLineJoin(.round)
            ctx.setLineCap(.round)
            ctx.strokePath()
            
            let seriesYPath = pathForSeries(series: accYValues, inRect: clippedRect, overrideYScale: accelerometerScale, extraYOffset: accelerometerOffset)
            ctx.addPath(seriesYPath.cgPath)
            ctx.setStrokeColor(UIColor.green.cgColor)
            ctx.setLineWidth(0.8)
            ctx.setLineJoin(.round)
            ctx.setLineCap(.round)
            ctx.strokePath()
            
            let seriesZPath = pathForSeries(series: accZValues, inRect: clippedRect, overrideYScale: accelerometerScale, extraYOffset: accelerometerOffset)
            ctx.addPath(seriesZPath.cgPath)
            ctx.setStrokeColor(UIColor.blue.cgColor)
            ctx.setLineWidth(0.8)
            ctx.setLineJoin(.round)
            ctx.setLineCap(.round)
            ctx.strokePath()
            
            if trailingAccXValues.count > 0 {
                var trailingRect = stripeRect
                trailingRect.size.width *= Double(trailingAccXValues.count) / Double(totalSamplesPerStripe / 3)
                trailingRect.origin.x = clippedRect.maxX
                
                let trailingSeriesXPath = pathForSeries(series: trailingAccXValues, inRect: trailingRect, overrideYScale: accelerometerScale, extraYOffset: accelerometerOffset)
                ctx.addPath(trailingSeriesXPath.cgPath)
                ctx.setStrokeColor(UIColor.red.withAlphaComponent(0.5).cgColor)
                ctx.strokePath()
                
                let trailingSeriesYPath = pathForSeries(series: trailingAccYValues, inRect: trailingRect, overrideYScale: accelerometerScale, extraYOffset: accelerometerOffset)
                ctx.addPath(trailingSeriesYPath.cgPath)
                ctx.setStrokeColor(UIColor.green.withAlphaComponent(0.5).cgColor)
                ctx.strokePath()
                
                let trailingSeriesZPath = pathForSeries(series: trailingAccZValues, inRect: trailingRect, overrideYScale: accelerometerScale, extraYOffset: accelerometerOffset)
                ctx.addPath(trailingSeriesZPath.cgPath)
                ctx.setStrokeColor(UIColor.blue.withAlphaComponent(0.5).cgColor)
                ctx.strokePath()
            }
            
        }
        ctx.restoreGState()
        
        return result
    }
    
    
    /// x, y, z in mG. Assumed H10 axes: +X toward feet, +Y toward wearer's left, +Z out of chest.
    func estimatePose(x: Double, y: Double, z: Double) -> H10BodyPose {
        let g = (x * x + y * y + z * z).squareRoot()
        let headUp = -x / g

        if headUp >= cos(30 * .pi / 180) { return .standing }
        guard abs(headUp) <= sin(30 * .pi / 180) else { return .unknown }

        // Roll about the long axis: 0 back, +90 right side, ±180 stomach, -90 left side.
        let roll = atan2(-y, z) * 180 / .pi
        let poses: [(Double, H10BodyPose)] = [(0, .back), (45, .rightTilt), (90, .rightSide), (-45, .leftTilt), (-90, .leftSide), (180, .stomach)]
        let (diff, pose) = poses.map { (a, p) in (min(abs(roll - a), 360 - abs(roll - a)), p) }.min { $0.0 < $1.0 }!
        return diff <= 22.5 ? pose : .unknown
    }
    
    func drawAccWithPoses(_ values:[Int32], _ trailingValues:[Int32], in stripeRect:CGRect) -> CGFloat {
        var result = 0.0
        
        var accMotionValues = [Int32]()
        var accXStart = 0.0
        var accYStart = 0.0
        var accZStart = 0.0
        var accXEnd = 0.0
        var accYEnd = 0.0
        var accZEnd = 0.0
        for i in stride(from: 0, to: values.count, by: 3) {
            let currx = values[i + 0]
            let curry = values[i + 1]
            let currz = values[i + 2]
            accMotionValues.append(-1000 + abs(currx) + abs(curry) + abs(currz))
            let a = 0.2
            if Double(i) < Double(values.count) * 0.4 {
                if accXStart == 0 {
                    accXStart = Double(currx)
                } else {
                    accXStart += (Double(currx) - accXStart) * a
                }
                if accYStart == 0 {
                    accYStart = Double(curry)
                } else {
                    accYStart += (Double(curry) - accYStart) * a
                }
                if accZStart == 0 {
                    accZStart = Double(currz)
                } else {
                    accZStart += (Double(currz) - accZStart) * a
                }
            } else if Double(i) < Double(values.count) * 0.8 {
                if accXEnd == 0 {
                    accXEnd = Double(currx)
                } else {
                    accXEnd += (Double(currx) - accXEnd) * a
                }
                if accYEnd == 0 {
                    accYEnd = Double(curry)
                } else {
                    accYEnd += (Double(curry) - accYEnd) * a
                }
                if accZEnd == 0 {
                    accZEnd = Double(currz)
                } else {
                    accZEnd += (Double(currz) - accZEnd) * a
                }
            }
        }
        
        let poseStart = estimatePose(x: accXStart, y: accYStart, z: accZStart)
        let poseEnd = estimatePose(x: accXEnd, y: accYEnd, z: accZEnd)
        
        var trailingAccMotionValues = [Int32]()
        for i in stride(from: 0, to: trailingValues.count, by: 3) {
            let currx = trailingValues[i + 0]
            let curry = trailingValues[i + 1]
            let currz = trailingValues[i + 2]
            trailingAccMotionValues.append(-1000 + abs(currx) + abs(curry) + abs(currz))
        }
        
        ctx.saveGState()
        if accMotionValues.count > 0 {
            var clippedRect = stripeRect
            if accMotionValues.count < totalSamplesPerStripe / 3 {
                clippedRect.size.width *= Double(accMotionValues.count) / Double(totalSamplesPerStripe / 3)
            }
            result = clippedRect.size.width
            
            ctx.clip(to: [stripeRect])
            
            let accelerometerOffset = 0.0
            let accelerometerScale = 0.02
            
            let seriesXPath = pathForSeries(series: accMotionValues, inRect: clippedRect, overrideYScale: accelerometerScale, extraYOffset: accelerometerOffset)
            ctx.addPath(seriesXPath.cgPath)
            ctx.setStrokeColor(UIColor.accCombinedColor.cgColor)
            ctx.setLineWidth(1.8)
            ctx.setLineJoin(.round)
            ctx.setLineCap(.round)
            ctx.strokePath()
            
            if trailingAccMotionValues.count > 0 {
                var trailingRect = stripeRect
                trailingRect.size.width *= Double(trailingAccMotionValues.count) / Double(totalSamplesPerStripe / 3)
                trailingRect.origin.x = clippedRect.maxX
                
                let trailingSeriesXPath = pathForSeries(series: trailingAccMotionValues, inRect: trailingRect, overrideYScale: accelerometerScale, extraYOffset: accelerometerOffset)
                ctx.addPath(trailingSeriesXPath.cgPath)
                ctx.setStrokeColor(UIColor.accCombinedColor.withAlphaComponent(0.5).cgColor)
                ctx.strokePath()
            }
            
        }
        
        ctx.restoreGState()
        
        let ps = NSMutableAttributedString(string: poseStart.rawValue, attributes: attrTimestamps)
        ctx.saveGState()
        ctx.scaleBy(x: 1.0, y: -1.0)
        ctx.translateBy(x: 10, y: -5 / PDF_POINT_MM)
        ctx.textPosition = CGPoint(x: 0, y: -2)
        CTLineDraw(CTLineCreateWithAttributedString(ps), ctx)
        ctx.restoreGState()
        
        let pe = NSMutableAttributedString(string: poseEnd.rawValue, attributes: attrTimestamps)
        ctx.saveGState()
        ctx.scaleBy(x: 1.0, y: -1.0)
        ctx.translateBy(x: stripeRect.width - 10 - pe.size().width, y: -5 / PDF_POINT_MM)
        ctx.textPosition = CGPoint(x: 0, y: -2)
        CTLineDraw(CTLineCreateWithAttributedString(pe), ctx)
        ctx.restoreGState()
        
        
        return result
    }
    
    
    
    
    
    
    
    
    
    
    var highlightTiles = false
    var drawGrid = true
    var lineColor = UIColor.black
    var trailingLineColor = UIColor.lightGray
    var lineWidth = CGFloat(0.75)
    
    func gridPathForScaleUnit(unit:CGFloat, inRect rect:CGRect) -> UIBezierPath {
        let result = UIBezierPath()
        
        let rectTopLeft = rect.origin
        let gridTopLeft = CGPoint(x: ceil(rectTopLeft.x / unit) * unit,
                                  y: ceil(rectTopLeft.y / unit) * unit)
        let rectBottomRight = CGPoint(x: rect.maxX, y: rect.maxY)
        var left = gridTopLeft.x
        var top = gridTopLeft.y

        while left < rectBottomRight.x {
            result.move(to: CGPoint(x: left, y: rectTopLeft.y))
            result.addLine(to: CGPoint(x: left, y: rectBottomRight.y))
            left += unit
        }
        
        while top < rectBottomRight.y {
            result.move(to: CGPoint(x: rectTopLeft.x, y: top))
            result.addLine(to: CGPoint(x: rectBottomRight.x, y: top))
            top += unit
        }
        
        return result
    }
    
    func pathForSeries(series:[Int32], inRect rect:CGRect, overrideYScale:CGFloat = 0, extraYOffset:CGFloat = 0) -> UIBezierPath {
        let y = (CGFloat(pagesWritten == 0 ? firstPageStripeHeight : stripeHeight) / 2.0) / PDF_POINT_MM
        let scale = (overrideYScale != 0) ? overrideYScale : (1.0 / PDF_POINT_MM) * mmmv / 1000.0
        let left = rect.minX
        let width = rect.width
        let count = CGFloat(series.count)
        var counter = CGFloat(0.0)
        let result = UIBezierPath()
        var first = true
        for value in series {
            counter = counter + 1
            let offset = (counter / count) * width
            let norm = y - CGFloat(value) * scale + extraYOffset
            if first {
                result.move(to: CGPoint(x: left + offset, y: norm))
                first = false
            } else {
                result.addLine(to: CGPoint(x: left + offset, y: norm))
            }
        }
        return result
    }
    
}
