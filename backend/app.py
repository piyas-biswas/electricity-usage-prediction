import os

import joblib
import numpy as np
from flask import Flask, jsonify, request

app = Flask(__name__)

# Needed when the Flutter web app (on Firebase Hosting) calls this API.
# Set ALLOWED_ORIGIN to your Hosting URL to restrict it (default: any origin).
ALLOWED_ORIGIN = os.environ.get('ALLOWED_ORIGIN', '*')


@app.after_request
def add_cors_headers(resp):
    resp.headers['Access-Control-Allow-Origin'] = ALLOWED_ORIGIN
    resp.headers['Access-Control-Allow-Headers'] = 'Content-Type'
    resp.headers['Access-Control-Allow-Methods'] = 'GET, POST, OPTIONS'
    return resp


FEATURES = ['Voltage', 'Sub_metering_1', 'Sub_metering_2',
            'Sub_metering_3', 'hour', 'day_of_week']
MAX_BATCH = 100

model = None
model_file = None
# MODEL_FILE overrides; otherwise prefer best_model.pkl, then linear_model.pkl.
for _name in [os.environ.get('MODEL_FILE'), 'best_model.pkl', 'linear_model.pkl']:
    if _name and os.path.exists(_name):
        try:
            model = joblib.load(_name)
            model_file = _name
            print(f'Model loaded successfully: {_name}')
            break
        except Exception as e:
            print(f'Model loading failed for {_name}:', e)


def parse_row(d):
    """Validate one input object and return it as a feature list."""
    if not isinstance(d, dict):
        raise ValueError('Each item must be a JSON object')
    for f in FEATURES:
        if f not in d:
            raise ValueError(f'Missing field: {f}')
    row = [float(d['Voltage']), float(d['Sub_metering_1']),
           float(d['Sub_metering_2']), float(d['Sub_metering_3']),
           int(d['hour']), int(d['day_of_week'])]
    if not 0 <= row[4] <= 23:
        raise ValueError('Hour must be between 0 and 23')
    if not 0 <= row[5] <= 6:
        raise ValueError('Day of week must be between 0 and 6')
    return row


def run(rows):
    preds = model.predict(np.array(rows))
    return [max(0.0, float(p)) for p in preds]  # power can't be negative


@app.get('/')
def home():
    return 'Energy Prediction API Running'


@app.get('/health')
def health():
    return jsonify({'status': 'ok', 'model_loaded': model is not None,
                    'model_file': model_file})


@app.post('/predict')
def predict():
    if model is None:
        return jsonify({'error': 'Model not loaded'}), 500
    data = request.get_json(silent=True)
    try:
        return jsonify({'prediction': run([parse_row(data)])[0]})
    except (ValueError, TypeError) as e:
        return jsonify({'error': str(e) or 'Invalid input'}), 400


@app.post('/predict_batch')
def predict_batch():
    if model is None:
        return jsonify({'error': 'Model not loaded'}), 500
    data = request.get_json(silent=True)
    items = data.get('items') if isinstance(data, dict) else None
    if not isinstance(items, list) or not items:
        return jsonify({'error': "Body must be {'items': [...]}"}), 400
    if len(items) > MAX_BATCH:
        return jsonify({'error': f'At most {MAX_BATCH} items per request'}), 400
    try:
        return jsonify({'predictions': run([parse_row(i) for i in items])})
    except (ValueError, TypeError) as e:
        return jsonify({'error': str(e) or 'Invalid input'}), 400


if __name__ == '__main__':
    # Set FLASK_DEBUG=1 only on your dev machine.
    app.run(host='0.0.0.0', port=int(os.environ.get('PORT', 5050)), debug=os.environ.get('FLASK_DEBUG') == '1')
