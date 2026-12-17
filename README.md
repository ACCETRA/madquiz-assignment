# SmartTracker

A Flutter app that records "activities": a photo taken with the camera, tagged
with your GPS position and the time. Activities are shown on a map and in a
searchable history, and are saved to a small REST API, with the five most
recent also cached on the device.

## Features

- **Map:** OpenStreetMap view (flutter_map) with your position and saved activities
- **History:** activity list with search by date, a details dialog and delete
- **Capture:** takes a photo and saves it with your current location
- **Offline:** captures are cached locally when the API is unreachable

## Run it

Start the API, which is Node 18+ with no dependencies:

```bash
cd server
npm start          # http://localhost:3000/api
```

Then run the app:

```bash
flutter pub get
flutter run
```

The app reaches the API at `10.0.2.2:3000` on the Android emulator and at
`localhost:3000` elsewhere. For a physical phone, pass your computer's LAN
address:

```bash
flutter run --dart-define=API_URL=http://192.168.1.20:3000/api
```

Debug builds allow plain HTTP for this. A release build needs an HTTPS server.

## API

| Method | Path | Result |
|---|---|---|
| `GET` | `/api/activities` | All activities, newest first |
| `POST` | `/api/activities` | Creates one from `latitude`, `longitude`, `timestamp` and an optional `imagePath`. Returns `201` with its `id` |
| `DELETE` | `/api/activities/:id` | `200` if deleted, `404` if not found |

Data is stored in `server/activities.json`.

## Checks

```bash
flutter analyze && flutter test
cd server && npm test
```
