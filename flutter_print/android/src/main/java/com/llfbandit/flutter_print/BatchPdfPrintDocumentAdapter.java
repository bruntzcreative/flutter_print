package com.llfbandit.flutter_print;

import android.app.Activity;
import android.app.Application.ActivityLifecycleCallbacks;
import android.graphics.pdf.PdfRenderer;
import android.os.Bundle;
import android.os.CancellationSignal;
import android.os.Handler;
import android.os.Looper;
import android.os.ParcelFileDescriptor;
import android.print.PageRange;
import android.print.PrintAttributes;
import android.print.PrintDocumentAdapter;
import android.print.PrintDocumentInfo;
import android.print.PrintManager;

import java.io.File;
import java.io.FileInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;

final class BatchPdfPrintDocumentAdapter extends PrintDocumentAdapter
    implements ActivityLifecycleCallbacks {
  private final File file;
  private final Activity activity;
  private final Messages.VoidResult result;
  private final Handler handler = new Handler(Looper.getMainLooper());
  private int pageCount;
  private int activeWrites;
  private volatile boolean finished;
  private boolean lifecycleRegistered;
  private boolean completed;
  private String writeFailure;
  private Throwable terminalError;

  BatchPdfPrintDocumentAdapter(File file, Activity activity, Messages.VoidResult result) {
    this.file = file;
    this.activity = activity;
    this.result = result;
  }

  void print(PrintManager manager, PrintAttributes attributes) {
    activity.getApplication().registerActivityLifecycleCallbacks(this);
    lifecycleRegistered = true;
    try {
      if (manager.print(file.getName(), this, attributes) == null) {
        fail(new Messages.FlutterError("PRINT_FAILED", "Could not start the print dialog", null));
      }
    } catch (Throwable e) {
      fail(e);
    }
  }

  @Override
  public void onLayout(PrintAttributes oldAttrs, PrintAttributes newAttrs,
                       CancellationSignal cancel, LayoutResultCallback callback, Bundle extras) {
    if (finished || cancel.isCanceled()) {
      callback.onLayoutCancelled();
      return;
    }
    try (ParcelFileDescriptor descriptor = ParcelFileDescriptor.open(
             file, ParcelFileDescriptor.MODE_READ_ONLY);
         PdfRenderer renderer = new PdfRenderer(descriptor)) {
      pageCount = renderer.getPageCount();
      PrintDocumentInfo info = new PrintDocumentInfo.Builder(file.getName())
          .setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT)
          .setPageCount(pageCount)
          .build();
      writeFailure = null;
      callback.onLayoutFinished(info, !newAttrs.equals(oldAttrs));
    } catch (IOException | RuntimeException e) {
      writeFailure = e.getMessage() == null ? e.toString() : e.getMessage();
      callback.onLayoutFailed(writeFailure);
    }
  }

  @Override
  public void onWrite(PageRange[] pages, ParcelFileDescriptor destination,
                      CancellationSignal cancel, WriteResultCallback callback) {
    if (finished) {
      try {
        destination.close();
        callback.onWriteCancelled();
      } catch (IOException e) {
        callback.onWriteFailed(e.getMessage());
      }
      return;
    }
    activeWrites++;
    new Thread(() -> {
      String failure = null;
      boolean cancelled = false;
      try (OutputStream out = new ParcelFileDescriptor.AutoCloseOutputStream(destination);
           InputStream in = new FileInputStream(file)) {
        byte[] buffer = new byte[8192];
        int length;
        while ((length = in.read(buffer)) != -1) {
          if (finished || cancel.isCanceled()) {
            cancelled = true;
            break;
          }
          out.write(buffer, 0, length);
        }
        cancelled |= finished || cancel.isCanceled();
      } catch (IOException | RuntimeException e) {
        failure = e.getMessage() == null ? e.toString() : e.getMessage();
      }
      String finalFailure = failure;
      boolean finalCancelled = cancelled;
      handler.post(() -> {
        activeWrites--;
        writeFailure = finalFailure;
        if (finalFailure != null) {
          callback.onWriteFailed(finalFailure);
        } else if (finalCancelled) {
          callback.onWriteCancelled();
        } else {
          // Android's spooler selects requested pages from this complete PDF.
          callback.onWriteFinished(new PageRange[]{new PageRange(0, pageCount - 1)});
        }
        completeIfFinished();
      });
    }, "flutter_print-write-batch").start();
  }

  @Override
  public void onFinish() {
    finished = true;
    completeIfFinished();
  }

  @Override
  public void onActivityDestroyed(Activity destroyedActivity) {
    if (destroyedActivity == activity) {
      // Finish after Android's lifecycle dispatch has destroyed its print delegate.
      handler.post(() -> fail(new Messages.FlutterError(
          "ACTIVITY_DESTROYED", "The printing Activity was destroyed", null)));
    }
  }

  @Override
  public void onActivityCreated(Activity activity, Bundle savedInstanceState) {}

  @Override
  public void onActivityStarted(Activity activity) {}

  @Override
  public void onActivityResumed(Activity activity) {}

  @Override
  public void onActivityPaused(Activity activity) {}

  @Override
  public void onActivityStopped(Activity activity) {}

  @Override
  public void onActivitySaveInstanceState(Activity activity, Bundle outState) {}

  private void fail(Throwable error) {
    if (completed) {
      return;
    }
    terminalError = error;
    finished = true;
    completeIfFinished();
  }

  private void completeIfFinished() {
    if (!finished || activeWrites != 0 || completed) {
      return;
    }
    completed = true;
    if (lifecycleRegistered) {
      activity.getApplication().unregisterActivityLifecycleCallbacks(this);
      lifecycleRegistered = false;
    }
    if (terminalError != null) {
      result.error(terminalError);
    } else if (writeFailure == null) {
      result.success();
    } else {
      result.error(new Messages.FlutterError("PRINT_FAILED", writeFailure, null));
    }
  }
}
