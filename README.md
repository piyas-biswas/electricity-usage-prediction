# Electricity Usage Prediction App

A Flutter mobile app that estimates household electricity load and cost from the appliances you switch on. Add your devices with their power in watts, turn them on or off, and the app shows the predicted load in kW, a Low / Normal / High level, an estimated cost, a 24-hour forecast and a 10-day energy outlook.

A Flask API serves a machine learning model trained on more than 2 million minute-level readings from the UCI Individual Household Electric Power Consumption dataset.

<!-- Replace with your own screenshots or a short GIF (put files in docs/screenshots/) -->
| Predict | Forecast | 10 Days |
|---|---|---|
| ![Predict](docs/screenshots/predict.png) | ![Forecast](docs/screenshots/forecast.png) | ![10 Days](docs/screenshots/outlook.png) |

**Demo video:** _add link_ &nbsp;|&nbsp; **Download APK:** _add link to the GitHub release_

## Features

- **Device manager:** add appliances with a name, wattage and room, edit or delete them, and switch each one on or off. Devices are saved on the phone.
- **Live prediction:** the gauge, level badge and cost update as you change devices, time of day or day of week.
- **What-if card:** shows how much load you would save by turning off the water heater and AC.
- **24-hour forecast:** an interactive chart with the typical day for comparison, plus peak and lowest hours.
- **10-day outlook:** expected energy (kWh) and cost over the next 10 days, based on how many hours per day your devices run.
- **History:** save readings, swipe to delete with undo.
- **Settings:** server URL and electricity price per kWh.
- Clear error messages, request timeouts and a retry button when the server is unreachable.

## How it works

```mermaid
flowchart LR
    A["Flutter app<br/>devices, predict, forecast, 10 days"] -->|JSON over HTTP(S)| B["Flask API<br/>/predict_batch"]
    B --> C[("best_model.pkl<br/>gradient boosting")]
    D["UCI dataset<br/>2M+ readings"] -->|train_model.py| C
```

The model predicts `Global_active_power` (kW) from six inputs: voltage, three sub-meter readings, hour of day and day of week.

The app turns your devices into sub-meter values. Each device belongs to one group, and the watts of the devices that are on are summed per group and divided by 60 to get watt-hours per minute:

| Group in the app | Dataset column |
|---|---|
| Kitchen | `Sub_metering_1` |
| Bedroom & Laundry | `Sub_metering_2` |
| Water heater / AC | `Sub_metering_3` |

For example, a 1,500 W water heater that is on contributes 25 Wh per minute to `Sub_metering_3`.

## Dataset

[Individual Household Electric Power Consumption](https://archive.ics.uci.edu/dataset/235/individual+household+electric+power+consumption) from the UCI Machine Learning Repository: one household near Paris, sampled every minute from December 2006 to November 2010 (2,075,259 rows, about 1.25% missing values).

The raw file is not stored in this repository. Download it and place `household_power_consumption.txt` in `backend/data/`.

> Hebrail, G. & Berard, A. (2006). Individual Household Electric Power Consumption [Dataset]. UCI Machine Learning Repository. https://doi.org/10.24432/C58K54

## Model and results

Models were trained on the earlier part of the data and tested on the later part (a chronological split, not a random one), so the test set is genuinely unseen future data.

- **Train:** 2006-12-16 to 2010-02-05
- **Test:** 2010-02-05 to 2010-11-26

| Model | R² | MAE (kW) |
|---|---|---|
| Baseline: training mean | -0.011 | 0.726 |
| Baseline: mean by hour of day | 0.131 | 0.613 |
| Linear regression | 0.802 | 0.300 |
| **Gradient boosting (monotonic constraints)** | **0.832** | **0.246** |

The served model is gradient boosting with monotonic constraints on the three sub-meters, so adding load can never lower the prediction. This costs a little accuracy compared with unconstrained boosting (R² 0.842) but keeps the on/off switches and the what-if card consistent.

Level badge thresholds come from the full data: **Low** below 0.60 kW (the median), **Normal** up to 2.47 kW (90th percentile), **High** above.

## Getting started

### Requirements

- Python 3.10 or newer
- Flutter SDK (Dart 3.5 or newer)
- An Android phone or emulator on the same network as the computer running the API

### 1. Backend

```bash
cd backend
python -m venv venv
venv\Scripts\activate            # Mac/Linux: source venv/bin/activate
pip install -r requirements.txt
```

Train the model (this writes `linear_model.pkl` and, if it wins, `best_model.pkl`):

```bash
python train_model.py data/household_power_consumption.txt
```

Start the API:

```bash
python app.py
```

Open `http://localhost:5050/health`. You should see `"model_loaded": true`.

Use the same Python environment for training and serving. A different scikit-learn version can make the saved model fail to load.

### 2. Flutter app

```bash
cd energy_prediction_app
flutter pub get
flutter run
```

On Android, add the following to `android/app/src/main/AndroidManifest.xml` if you use a plain `http` server:

```xml
<uses-permission android:name="android.permission.INTERNET"/>
<application android:usesCleartextTraffic="true" ...>
```

### 3. Connect the app to the API

Open the **Settings** tab, enter `http://YOUR_PC_IP:5050`, tap **Test connection**, then **Save**. Find your IP with `ipconfig` (Windows) or `ifconfig` (Mac/Linux). On an Android emulator use `http://10.0.2.2:5050`.

You can also set the default URL at build time:

```bash
flutter run --dart-define=API_URL=https://your-api.example.com
```

## API

Feature order is fixed: `Voltage`, `Sub_metering_1`, `Sub_metering_2`, `Sub_metering_3`, `hour` (0-23), `day_of_week` (0 = Monday). Sub-meter values are watt-hours per minute.

| Method | Path | Purpose |
|---|---|---|
| GET | `/health` | Server and model status |
| POST | `/predict` | One prediction |
| POST | `/predict_batch` | Up to 100 predictions in one request |

`POST /predict`

```json
{ "Voltage": 240, "Sub_metering_1": 0, "Sub_metering_2": 0,
  "Sub_metering_3": 25, "hour": 19, "day_of_week": 5 }
```

Response: `{ "prediction": 2.47 }`

`POST /predict_batch`

```json
{ "items": [ { "...": "same fields as above" } ] }
```

Response: `{ "predictions": [2.47, 1.44] }`

Invalid input returns `{ "error": "..." }` with status 400. Predictions are never negative.

Environment variables: `MODEL_FILE` (override the model file), `ALLOWED_ORIGIN` (CORS, default `*`), `PORT`, `FLASK_DEBUG=1` (development only).

## Deployment (optional)

The API can run on Google Cloud Run using the included `Dockerfile`, and the Flutter web build can be served from Firebase Hosting.

```bash
gcloud run deploy energy-api --source backend --region asia-south1 --allow-unauthenticated --max-instances 2
flutter build web --release --dart-define=API_URL=https://YOUR-SERVICE-URL
firebase deploy
```

Pin the same scikit-learn version in `requirements-prod.txt` that you trained with. The API has no authentication, so it is suitable for a demo, not for sensitive use.

## Project structure

```
energy-prediction/
├── backend/
│   ├── app.py                  Flask API
│   ├── train_model.py          Training and evaluation script
│   ├── requirements.txt
│   ├── requirements-prod.txt   Pinned dependencies for deployment
│   ├── Dockerfile              Cloud Run image
│   └── data/                   Dataset (not committed)
├── notebooks/
│   └── model_training_clean.ipynb
├── energy_prediction_app/      Flutter app
│   ├── pubspec.yaml
│   └── lib/
│       ├── main.dart
│       ├── models.dart
│       ├── providers.dart
│       ├── api_service.dart
│       ├── pages/              predict, forecast, 10-day outlook, history, settings
│       └── widgets/            device manager
├── docs/                       Screenshots and user guide
└── README.md
```

## Limitations

- The model **estimates household power from voltage, sub-meter loads and time of day**. It does not forecast from past usage, so it is closer to a load calculator than a time-series forecaster. Lag-based forecasting is the main next step.
- The data comes from **one French household** (2006-2010), not from Bangladeshi homes or modern appliances. Results are estimates and are not a substitute for a meter reading.
- The sub-meters cover only three circuits. A bedroom has no meter of its own, so bedroom devices are grouped with the laundry circuit as an approximation.
- The water heater and AC circuit reached about 31 Wh per minute (around 1,860 W) in the training data. Loads above that are outside what the model has seen, and the prediction stops rising.
- Day-of-week effects are small, so the 10-day bars are close to each other.
- The 10-day outlook assumes the same devices, voltage and daily running hours every day.
- Costs use a single flat price per kWh, not slab-based tariffs.

## Roadmap

- Forecast from lagged usage (previous hours, days and weeks) and compare against a "same hour yesterday" baseline
- Prediction intervals instead of a single number
- Per-device running hours
- Bangladesh slab-based tariff and monthly bill estimate
- Collect real appliance data with smart plugs or current sensors
- Bangla language support
- Unit tests and continuous integration

## Tech stack

Flutter, Dart, Riverpod, fl_chart, shared_preferences, http · Python, Flask, scikit-learn, pandas, NumPy, joblib · Docker, Google Cloud Run, Firebase Hosting


## Author

**Your Name** · [GitHub](https://github.com/YOUR_USERNAME) · [LinkedIn](https://www.linkedin.com/in/YOUR_PROFILE)
