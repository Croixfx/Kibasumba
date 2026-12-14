# Kibasumba

Maternal health platform: Django API (`backend/`), React portal for health
workers (`frontend-admin/`) and Flutter app for mothers (`frontend/`).

## Run with Docker

Start Docker Desktop, then from this folder:

```
docker compose up -d
```

- Web portal (health workers): http://localhost:5173
- Mothers' app in the browser: http://localhost:8080
- API: http://localhost:8000/healthz

The mothers' app is compiled into its container, so after editing
`frontend/` run `docker compose up -d --build app`.

First time only, create your admin login (phone as `07XXXXXXXX`):

```
docker compose exec backend python manage.py createsuperuser
```

### Test users (one click, no password)

With Docker, both login screens show a "Test users (development only)" box:

| Where | Link | State |
|---|---|---|
| Mothers' app | Mother, no pregnancy record yet (0700000101) | empty account, reset on every click |
| Mothers' app | Mother, 10 weeks pregnant, 1 ANC visit (0700000102) | has a record and a visit |
| Web portal | Midwife (0700000201), Admin (0700000301) | staff |

The accounts are created on first use. The feature is off unless `DEBUG` is on
and `DEV_QUICK_LOGIN=true` (set only in `docker-compose.yml`, never in
`render.yaml`); when off, the backend answers 404 and the boxes do not appear.

Other commands:

```
docker compose logs -f backend    # SMS codes are printed here
docker compose down               # stop; data is kept
docker compose down -v            # stop and DELETE the database and caches
docker compose up -d --build      # after changing requirements.txt
docker compose up -d --build -V   # after changing package.json
```

## Android app

Docker builds the APK; it does not run an emulator.

```
docker compose run --rm apk       # writes dist/kibasumba.apk
```

The default build talks to `10.0.2.2:8000` (Android emulator). For a real
phone on the same Wi-Fi, in PowerShell, with your computer's IP:

```
$env:BIND_IP="0.0.0.0"; $env:EXTRA_ALLOWED_HOSTS="192.168.1.20"
docker compose up -d
$env:API_URL="http://192.168.1.20:8000"
docker compose run --rm apk
```

Only do this on a network you trust: this setup runs in debug mode.
