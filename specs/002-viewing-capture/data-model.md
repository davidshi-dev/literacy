# Data Model 002: Viewing Capture and Sharing

No schema change: `SchemaV2` stays.

- **CaptureOrigin** (stored on a sighting as a string): `screenshot` (shown as Reading),
  `keyboard` (Writing), `viewing` (Viewing).
- **Store location**: `Vocabulary.store` in the App Group container. The app's earlier private
  copy is moved there once.
- **CaptureSource** (transient): an image, or a text.
- **SharedPayload** (transient): image data, PDF data, text, a link with optional page text, or
  an unsupported item, as the sharing app supplied it.
- **ShareBatch** (transient, extension only): up to 10 pages (an image or a PDF page each) plus
  the count skipped and the messages for declined items. Holds raw sources; one page has a
  session at a time.
