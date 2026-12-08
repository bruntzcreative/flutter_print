package com.llfbandit.flutter_print;

import com.tom_roush.pdfbox.io.MemoryUsageSetting;
import com.tom_roush.pdfbox.multipdf.PDFMergerUtility;

import java.io.File;
import java.io.IOException;
import java.util.List;

final class PdfBatchMerger {
  private PdfBatchMerger() {}

  static void prepare(List<String> filePaths, String outputPath) throws IOException {
    if (filePaths.isEmpty()) {
      throw new IOException("The batch must contain at least one PDF");
    }
    File output = new File(outputPath).getCanonicalFile();
    File directory = output.getParentFile();
    if (directory == null || !directory.isDirectory()) {
      throw new IOException("The output directory must already exist");
    }

    PDFMergerUtility merger = new PDFMergerUtility();
    merger.setDocumentMergeMode(PDFMergerUtility.DocumentMergeMode.OPTIMIZE_RESOURCES_MODE);
    for (String filePath : filePaths) {
      File source = new File(filePath).getCanonicalFile();
      if (!source.isFile() || !source.canRead() || source.equals(output)) {
        throw new IOException("Each source must be a readable file distinct from the output");
      }
      merger.addSource(source);
    }
    if (!output.createNewFile()) {
      throw new IOException("The output file must not already exist");
    }
    try {
      merger.setDestinationFileName(output.getPath());
      merger.mergeDocuments(MemoryUsageSetting.setupTempFileOnly().setTempDir(directory));
    } catch (IOException | RuntimeException | Error e) {
      if (!output.delete()) {
        e.addSuppressed(new IOException("Could not remove the incomplete batch PDF"));
      }
      throw e;
    }
  }
}
