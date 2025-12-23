// Ask for input & output folders
inputDir = getDirectory("Choose Input Folder");
outputDir = getDirectory("Choose Results Output Folder");

// Create dialog for user parameters
Dialog.create("Batch analysis parameters");
Dialog.addNumber("Lower Threshold (0-255, based on calibration)", 0);
Dialog.addNumber("Upper Threshold (0-255, based on calibration)", 6);
Dialog.addNumber("Min. Particle Size (px^2, >= 0)", 50000);
Dialog.addNumber("Max. Particle Size (px^2, Infinity for no limit)", 1e12);
Dialog.addNumber("Closed wound area threshold (px^2)", 1000);
Dialog.show();

// Get dialog values
lowThr = Dialog.getNumber();
highThr = Dialog.getNumber();
minSize = Dialog.getNumber();
maxSize = Dialog.getNumber();
closedAreaThr = Dialog.getNumber();

// Clamp to ImageJ-friendly bounds
lowThr = maxOf(0, minOf(255, lowThr));
highThr = maxOf(0, minOf(255, highThr));
if (highThr < lowThr) {
    temp = highThr;
    highThr = lowThr;
    lowThr = temp;
}
minSize = maxOf(0, minSize);
if (maxSize < minSize) maxSize = minSize;
closedAreaThr = maxOf(0, closedAreaThr);

// File loop
run("Clear Results");
fileList = getFileList(inputDir);
nimages = lengthOf(fileList);

setBatchMode(true);
// A failsafe is added that checks whether the file is an image before opening
for (i = 0; i < nimages; i++) {
    fileName = fileList[i];
    if (endsWith(fileName, ".tif") || endsWith(fileName, ".jpg") || endsWith(fileName, ".png")) {
        fullPath = inputDir + fileName;
        open(fullPath);
        startRow = nResults;
        // Image processing
        run("Find Edges");
        setThreshold(lowThr, highThr);
        run("Convert to Mask");
        run("Analyze Particles...", "size="+minSize+"-"+maxSize+" display add");

        // Determine primary wound (largest area) for this image
        endRow = nResults - 1;
        woundCount = nResults - startRow;
        maxArea = -1;
        maxRow = -1;
        if (woundCount > 0) {
            for (r = startRow; r <= endRow; r++) {
                areaValue = getResult("Area", r);
                if (areaValue > maxArea) {
                    maxArea = areaValue;
                    maxRow = r;
                }
            }
        }

        // Save processed image for QC
        processedName = File.nameWithoutExtension(fileName) + "_processed.tif";
        saveAs("Tiff", outputDir + processedName);
        close();

        // Mark primary wound and closed status
        if (woundCount == 0) {
            row = nResults;
            setResult("Label", row, fileName);
            setResult("Area", row, 0);
            setResult("WoundCount", row, 0);
            setResult("PrimaryWound", row, 0);
            setResult("WoundStatus", row, "closed");
        } else {
            for (r = startRow; r <= endRow; r++) {
                setResult("WoundCount", r, woundCount);
                if (r == maxRow) {
                    setResult("PrimaryWound", r, 1);
                    if (maxArea < closedAreaThr) {
                        setResult("Area", r, 0);
                        setResult("WoundStatus", r, "closed");
                    } else {
                        setResult("WoundStatus", r, "open");
                    }
                } else {
                    setResult("PrimaryWound", r, 0);
                    setResult("WoundStatus", r, "secondary");
                }
            }
        }
    }
}

// Add well/time columns and sort for Excel
totalResults = nResults;
for (r = 0; r < totalResults; r++) {
    label = getResult("Label", r);
    well = "";
    timeHr = -1;
    if (matches(label, ".*[A-Za-z][0-9]+.*")) {
        well = replace(label, ".*?([A-Za-z][0-9]+).*", "$1");
    }
    if (matches(label, ".*[0-9]+h.*")) {
        timeHr = parseInt(replace(label, ".*?([0-9]+)h.*", "$1"));
    }
    setResult("Well", r, well);
    setResult("Time (h)", r, timeHr);
    sortKey = well + "-" + zeroPad(timeHr, 4);
    if (well == "" || timeHr < 0) sortKey = "ZZZ-9999";
    setResult("SortKey", r, sortKey);
}
Table.sort("Results", "SortKey");

// Save results once, after the loop finishes
savePath = outputDir + "results.csv";
saveAs("Results", savePath);
print("Results saved to: " + savePath);

function zeroPad(value, width) {
    s = "" + value;
    while (lengthOf(s) < width) {
        s = "0" + s;
    }
    return s;
}
