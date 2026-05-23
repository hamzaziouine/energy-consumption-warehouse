#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""
ASHRAE energy consumption — 3-model Spark MLlib pipeline benchmark
==================================================================

Mirrors notebook 02 but runs via spark-submit for explicit memory control
(bypasses Zeppelin's 1 GB default executor heap that OOMs on 20M rows).

Run inside the HDP sandbox container:

  spark-submit \
    --master yarn-client \
    --driver-memory 1g \
    --executor-memory 2g \
    --num-executors 1 \
    --executor-cores 2 \
    --conf spark.sql.shuffle.partitions=20 \
    /tmp/project_scripts/train_models.py

Writes results to /tmp/hive_logs/train_models_results.json
"""

import json
import time
from pyspark.sql import SparkSession
from pyspark.sql.functions import (
    col, hour, dayofweek, dayofmonth, when, lit, avg, abs as F_abs,
    broadcast, count, sqrt, round as F_round, desc,
    log1p, expm1, exp,
)
from pyspark.sql.window import Window
from pyspark.ml import Pipeline
from pyspark.ml.feature import (
    StringIndexer, OneHotEncoderEstimator, VectorAssembler, StandardScaler,
)
from pyspark.ml.regression import LinearRegression, RandomForestRegressor, GBTRegressor
from pyspark.ml.evaluation import RegressionEvaluator

ORC_PATH = "/user/hive/spark_consumable/fact_meter_readings"
SAMPLE_FRACTION = 0.05    # 5% gives ~1M train / 200k test, fits in 2 GB executor
RESULTS_JSON = "/tmp/hive_logs/train_models_results.json"

# ---------------------------------------------------------------------------
spark = SparkSession.builder \
    .appName("ASHRAE-train-models") \
    .config("spark.sql.shuffle.partitions", "20") \
    .config("spark.serializer", "org.apache.spark.serializer.KryoSerializer") \
    .getOrCreate()
sc = spark.sparkContext
sc.setLogLevel("WARN")

print("Spark version:", spark.version)
print("Default parallelism:", sc.defaultParallelism)

# ---------------------------------------------------------------------------
# 1. Load Hive-Spark consumable ORC
factDF = spark.read.format("orc").load(ORC_PATH)
print("Lignes ORC totales :", factDF.count())

# 2. Feature engineering temporel
df = factDF \
    .withColumn("hour_of_day",  hour(col("reading_ts"))) \
    .withColumn("day_of_week",  dayofweek(col("reading_ts"))) \
    .withColumn("day_of_month", dayofmonth(col("reading_ts"))) \
    .withColumn("is_weekend",   when(col("day_of_week").isin(1, 7), 1).otherwise(0)) \
    .withColumn("season",
        when(col("month").isin(12, 1, 2),  "winter")
        .when(col("month").isin(3,  4, 5), "spring")
        .when(col("month").isin(6,  7, 8), "summer")
        .otherwise("autumn")
    ) \
    .withColumn("building_age",
        when(col("year_built").isNotNull(), col("year") - col("year_built"))
        .otherwise(lit(50))
    ) \
    .withColumn("is_peak_hour",
        when(
            ((col("hour_of_day").between(8, 10)) | (col("hour_of_day").between(17, 20)))
            & (col("is_weekend") == 0),
            1
        ).otherwise(0)
    ) \
    .withColumn("meter_dbl", col("meter").cast("double"))

# 3. Meteo NULL imputation by site+month
w = Window.partitionBy("site_id", "month")
df = df \
    .withColumn("air_temperature_filled",
        when(col("air_temperature").isNotNull(), col("air_temperature"))
         .otherwise(avg("air_temperature").over(w))
    ) \
    .withColumn("dew_temperature_filled",
        when(col("dew_temperature").isNotNull(), col("dew_temperature"))
         .otherwise(avg("dew_temperature").over(w))
    ) \
    .withColumn("wind_speed_filled",
        when(col("wind_speed").isNotNull(), col("wind_speed"))
         .otherwise(avg("wind_speed").over(w))
    )

# 4. Drop residual NULLs + log-transform target (ASHRAE convention)
#    meter_reading is heavily right-skewed (large industrial facilities skew the mean
#    by orders of magnitude). The Kaggle competition itself uses RMSLE as the metric
#    precisely for this reason. We train on log1p(meter_reading), then expm1 to recover
#    the prediction in kWh for the human-readable metrics.
df_clean = df.na.drop(subset=[
    "square_feet", "air_temperature_filled", "dew_temperature_filled",
    "wind_speed_filled", "meter_reading", "primary_use",
])
df_clean = df_clean.filter(col("meter_reading") >= 0) \
                   .withColumn("target_log", log1p(col("meter_reading")))
print("Lignes nettoyees :", df_clean.count())

# 5. Chronological split (months 1-10 train, 11-12 test) + sampling for memory
train_full = df_clean.filter(col("month") <= 10)
test_full  = df_clean.filter(col("month") > 10)
trainDF = train_full.sample(False, SAMPLE_FRACTION, seed=42).cache()
testDF  = test_full.sample(False, SAMPLE_FRACTION, seed=42).cache()
n_train = trainDF.count()
n_test  = testDF.count()
print("Sample TRAIN:", n_train, " TEST:", n_test)

# 6. Pipeline stages
primaryUseIndexer = StringIndexer(inputCol="primary_use", outputCol="primary_use_idx", handleInvalid="keep")
seasonIndexer     = StringIndexer(inputCol="season",      outputCol="season_idx",      handleInvalid="keep")
meterIndexer      = StringIndexer(inputCol="meter_dbl",   outputCol="meter_idx",       handleInvalid="keep")
oneHot = OneHotEncoderEstimator(
    inputCols=["primary_use_idx", "season_idx", "meter_idx"],
    outputCols=["primary_use_vec", "season_vec", "meter_vec"],
    handleInvalid="keep",
)
featureCols = [
    "primary_use_vec", "season_vec", "meter_vec",
    "hour_of_day", "day_of_week", "is_weekend", "is_peak_hour",
    "square_feet", "building_age",
    "air_temperature_filled", "dew_temperature_filled", "wind_speed_filled",
]
assembler = VectorAssembler(inputCols=featureCols, outputCol="features_raw")
scaler = StandardScaler(inputCol="features_raw", outputCol="features",
                        withMean=False, withStd=True)

LABEL = "target_log"   # train on log1p(meter_reading); back-transform for metrics
# Evaluators on raw (kWh) scale after expm1 back-transform
rmseEval = RegressionEvaluator(labelCol="meter_reading", predictionCol="prediction_kwh", metricName="rmse")
maeEval  = RegressionEvaluator(labelCol="meter_reading", predictionCol="prediction_kwh", metricName="mae")
r2Eval   = RegressionEvaluator(labelCol="meter_reading", predictionCol="prediction_kwh", metricName="r2")

base_stages = [primaryUseIndexer, seasonIndexer, meterIndexer, oneHot, assembler, scaler]

results = {
    "sample_fraction": SAMPLE_FRACTION,
    "n_train": n_train,
    "n_test": n_test,
    "models": {},
}

# 7. Train Linear Regression (reduced maxIter for memory)
print("\n=== Linear Regression ===")
lr = LinearRegression(labelCol=LABEL, featuresCol="features",
                      maxIter=20, regParam=0.05, elasticNetParam=0.5,
                      solver="l-bfgs")
t0 = time.time()
modelLR = Pipeline(stages=base_stages + [lr]).fit(trainDF)
trainTimeLR = time.time() - t0
predLR = modelLR.transform(testDF).withColumn("prediction_kwh", expm1(col("prediction")))
rmseLR = rmseEval.evaluate(predLR); maeLR = maeEval.evaluate(predLR); r2LR = r2Eval.evaluate(predLR)
print("LR train={:.1f}s RMSE={:.2f} MAE={:.2f} R2={:.4f}".format(trainTimeLR, rmseLR, maeLR, r2LR))
results["models"]["LR"] = {"train_s": round(trainTimeLR, 1), "rmse": round(rmseLR, 2), "mae": round(maeLR, 2), "r2": round(r2LR, 4)}

# 8. Random Forest (reduced trees+depth for memory)
print("\n=== Random Forest ===")
rf = RandomForestRegressor(labelCol=LABEL, featuresCol="features",
                           numTrees=20, maxDepth=8, maxBins=48,
                           subsamplingRate=0.7, seed=42)
t0 = time.time()
modelRF = Pipeline(stages=base_stages + [rf]).fit(trainDF)
trainTimeRF = time.time() - t0
predRF = modelRF.transform(testDF).withColumn("prediction_kwh", expm1(col("prediction")))
rmseRF = rmseEval.evaluate(predRF); maeRF = maeEval.evaluate(predRF); r2RF = r2Eval.evaluate(predRF)
print("RF train={:.1f}s RMSE={:.2f} MAE={:.2f} R2={:.4f}".format(trainTimeRF, rmseRF, maeRF, r2RF))
results["models"]["RF"] = {"train_s": round(trainTimeRF, 1), "rmse": round(rmseRF, 2), "mae": round(maeRF, 2), "r2": round(r2RF, 4)}

# 9. Gradient-Boosted Trees (reduced iter+depth)
print("\n=== Gradient-Boosted Trees ===")
gbt = GBTRegressor(labelCol=LABEL, featuresCol="features",
                   maxIter=20, maxDepth=6, maxBins=48,
                   stepSize=0.1, seed=42)
t0 = time.time()
modelGBT = Pipeline(stages=base_stages + [gbt]).fit(trainDF)
trainTimeGBT = time.time() - t0
predGBT = modelGBT.transform(testDF).withColumn("prediction_kwh", expm1(col("prediction")))
rmseGBT = rmseEval.evaluate(predGBT); maeGBT = maeEval.evaluate(predGBT); r2GBT = r2Eval.evaluate(predGBT)
print("GBT train={:.1f}s RMSE={:.2f} MAE={:.2f} R2={:.4f}".format(trainTimeGBT, rmseGBT, maeGBT, r2GBT))
results["models"]["GBT"] = {"train_s": round(trainTimeGBT, 1), "rmse": round(rmseGBT, 2), "mae": round(maeGBT, 2), "r2": round(r2GBT, 4)}

# 10. Best model + errors by primary_use
best_name, best_metrics = max(results["models"].items(), key=lambda kv: (kv[1]["r2"] if kv[1]["r2"] is not None else -1))
results["best_model"] = best_name
print("\nBEST MODEL:", best_name, best_metrics)

best_pred = {"LR": predLR, "RF": predRF, "GBT": predGBT}[best_name]
# Compute residuals on the kWh scale (back-transformed) for human-readable analysis
errByUse = best_pred \
    .withColumn("residual", col("meter_reading") - col("prediction_kwh")) \
    .withColumn("abs_residual", F_abs(col("residual"))) \
    .groupBy("primary_use") \
    .agg(
        count("*").alias("nb_predictions"),
        F_round(avg("abs_residual"), 2).alias("mae"),
        F_round(sqrt(avg(col("residual") * col("residual"))), 2).alias("rmse"),
        F_round(avg(col("meter_reading")), 2).alias("avg_target"),
    ) \
    .orderBy(desc("rmse"))
errByUseRows = errByUse.collect()
results["errors_by_use"] = [r.asDict() for r in errByUseRows]
print("\nErreurs par primary_use :")
for r in errByUseRows:
    print(" ", r["primary_use"], r["nb_predictions"], r["mae"], r["rmse"], r["avg_target"])

# 11. Save results JSON
with open(RESULTS_JSON, "w") as f:
    json.dump(results, f, indent=2)
print("\nResults saved:", RESULTS_JSON)

trainDF.unpersist()
testDF.unpersist()
spark.stop()
