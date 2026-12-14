"""
Retrain the energy model on the UCI household power consumption data.

Usage (from the backend folder):
    python train_model.py household_power_consumption.txt
    python train_model.py data.csv --sep ,          # your small CSV also works

Outputs:
    linear_model.pkl   LinearRegression  (the file app.py loads)
    best_model.pkl     only if a different model beat it on the test period
"""
import argparse
import os

import joblib
import numpy as np
import pandas as pd
from sklearn.ensemble import HistGradientBoostingRegressor
from sklearn.linear_model import LinearRegression
from sklearn.metrics import mean_absolute_error, r2_score

FEATURES = ['Voltage', 'Sub_metering_1', 'Sub_metering_2',
            'Sub_metering_3', 'hour', 'day_of_week']   # must match app.py
TARGET = 'Global_active_power'

def make_gb():
    # More load on a sub-meter can never lower the prediction. This keeps the
    # app's switches and the what-if card sensible. Order = FEATURES.
    return HistGradientBoostingRegressor(
        max_iter=200, random_state=0, monotonic_cst=[0, 1, 1, 1, 0, 0])


ap = argparse.ArgumentParser()
ap.add_argument('path')
ap.add_argument('--sep', default=';')
ap.add_argument('--out', default='.')
args = ap.parse_args()

# ---- 1. Load and clean ----
df = pd.read_csv(args.path, sep=args.sep, na_values=['?'], low_memory=False)
print(f'Loaded {len(df):,} rows')
df['dt'] = pd.to_datetime(df['Date'] + ' ' + df['Time'],
                          format='%d/%m/%Y %H:%M:%S')
cols = [TARGET, 'Voltage', 'Sub_metering_1', 'Sub_metering_2', 'Sub_metering_3']
df[cols] = df[cols].apply(pd.to_numeric, errors='coerce')
before = len(df)
df = df.dropna(subset=cols).sort_values('dt').reset_index(drop=True)
print(f'Dropped {before - len(df):,} rows with missing values')
print(f'Period: {df.dt.min()}  ->  {df.dt.max()}  ({df.dt.dt.date.nunique()} days)')

df['hour'] = df.dt.dt.hour
df['day_of_week'] = df.dt.dt.dayofweek          # Monday = 0, same as the app

# ---- 2. Time-based split (no shuffling!) ----
cut = int(len(df) * 0.8)
train, test = df.iloc[:cut], df.iloc[cut:]
Xtr, ytr, Xte, yte = train[FEATURES], train[TARGET], test[FEATURES], test[TARGET]
print(f'Train: {train.dt.min():%Y-%m-%d} to {train.dt.max():%Y-%m-%d}')
print(f'Test : {test.dt.min():%Y-%m-%d} to {test.dt.max():%Y-%m-%d}\n')

# ---- 3. Train and compare ----
def report(name, pred):
    r2, mae = r2_score(yte, pred), mean_absolute_error(yte, pred)
    print(f'{name:<28} R2 = {r2:6.3f}   MAE = {mae:.3f} kW')
    return mae

results = {}
base_mae = report('Baseline (train mean)', np.full(len(yte), ytr.mean()))
hour_mean = train.groupby('hour')[TARGET].mean()
report('Baseline (mean by hour)', test['hour'].map(hour_mean))

lin = LinearRegression().fit(Xtr.to_numpy(), ytr)
results['linear'] = (report('Linear regression', lin.predict(Xte.to_numpy())), lin)

gb = make_gb().fit(Xtr.to_numpy(), ytr)
results['boosting'] = (report('Gradient boosting (monotonic)', gb.predict(Xte.to_numpy())), gb)

# ---- 4. Save ----
os.makedirs(args.out, exist_ok=True)
# Refit on all data so the saved model has seen the most recent period.
final_lin = LinearRegression().fit(df[FEATURES].to_numpy(), df[TARGET])
joblib.dump(final_lin, os.path.join(args.out, 'linear_model.pkl'))
print('\nSaved linear_model.pkl')
print('Coefficients:', dict(zip(FEATURES, final_lin.coef_.round(4))))

best = min(results, key=lambda k: results[k][0])
if best != 'linear':
    final_gb = make_gb().fit(df[FEATURES].to_numpy(), df[TARGET])
    joblib.dump(final_gb, os.path.join(args.out, 'best_model.pkl'))
    print('Saved best_model.pkl (gradient boosting was better on the test period).')
    print('app.py loads best_model.pkl automatically when it exists.')

# ---- 5. Numbers for the Flutter app ----
print('\n--- Suggested Low / High values for the app (models.dart _levels) ---')
for col, name in [('Sub_metering_1', 'Kitchen'), ('Sub_metering_2', 'Bedroom & Laundry')]:
    active = df.loc[df[col] > 0, col]
    print(f'{name:<20} Low = {active.median():.0f}   High = {active.quantile(0.9):.0f}'
          f'   (active {len(active) / len(df):.0%} of the time)')
on = df.loc[df['Sub_metering_3'] > 0, 'Sub_metering_3']
print(f'Water heater/AC      On  = {on.median():.0f}   Max = {on.max():.0f}')

q = df[TARGET].quantile([0.5, 0.9])
print(f"\n--- Level thresholds for levelOf() in models.dart ---")
print(f"Low < {q[0.5]:.2f} kW (median)   Normal < {q[0.9]:.2f} kW (90th percentile)   High above")

print('\n--- typicalByHour for models.dart ---')
print([round(v, 3) for v in df.groupby('hour')[TARGET].mean()])
