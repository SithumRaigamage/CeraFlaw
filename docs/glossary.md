# Glossary

| Term | Meaning |
|---|---|
| **Batch** | A production run of tiles inspected together. Identified by a free-text batch ID that the operator enters. |
| **Inspection** | One start-to-finish detection run for a batch. Saved as one row in production history. |
| **Tile size** | Nominal tile dimensions in centimetres. The app offers 30x30, 30x60, 60x60 and 60x120. Stored as text with the inspection; it does not change detection. |
| **Edge chipping** | A piece broken off the tile edge or corner. Model class `edge-chipping`. |
| **Surface defect** | A blemish on the glazed face: pinholes, spots, glaze faults. Model class `surface-defect`. |
| **Line / crack** | A linear fracture or hairline crack across the tile. Model class `line/crack`. |
| **Counting line** | A vertical line across the frame at `CERAFLAW_LINE_X`. A defect is counted when its centre comes within `CERAFLAW_LINE_OFFSET` pixels of it. |
| **Tracker** | The centroid tracker that gives each detected defect a stable ID between frames so it is counted once. |
| **Detection worker** | The backend thread that reads the camera, runs the model and updates counts. |
| **Backend** | The Python service (`backend/`, package `ceraflaw`) that runs detection and serves the REST API. |
| **App / frontend** | The Flutter desktop application (`frontend/`) operators use. |
| **Weights** | A trained YOLO model file (`*.pt`) in `backend/models/`. |
| **Confidence** | The model's score for a detection, 0 to 1. Detections below `CERAFLAW_CONFIDENCE` are ignored. |
| **MJPEG** | Motion JPEG: a stream of JPEG images over one HTTP response, used by `/api/detection/stream`. |
