// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4481 -- how long the browser keeps a printed PDF's hidden frame and blob: removing them at once closes the print
// dialog in some browsers, so they stay until the dialog has long been answered.

/// The time the hidden print frame and its blob stay after the dialog opened.
const pdfPrintFrameKept = Duration(minutes: 1);
