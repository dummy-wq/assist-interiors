/// Outcome returned when saving a PDF document to the user's Downloads location.
class PdfSaveOutcome {
  final bool saved;
  final bool canceled;
  final String? displayLocation;
  final String? filePath;
  final String? errorMessage;

  const PdfSaveOutcome({
    required this.saved,
    this.canceled = false,
    this.displayLocation,
    this.filePath,
    this.errorMessage,
  });
}
