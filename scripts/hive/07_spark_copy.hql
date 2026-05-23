-- =============================================================================
-- SCRIPT 07 : COPIE NON-ACID POUR SPARK (lecture ORC directe)
-- =============================================================================
-- Spark 2.3 sur HDP 3 ne sait pas lire les fichiers ORC ACID generes par Hive
-- (struct 'row' wrapper, vectorized reader incompatible). On cree une table
-- externe ORC non-transactionnelle qui est une copie identique de
-- fact_meter_readings, et que Spark peut lire directement.
-- =============================================================================

USE energy_warehouse;

-- Tez memory tuning identique au script 03 (necessaire chaque session)
SET hive.execution.engine             = tez;
SET hive.exec.dynamic.partition       = true;
SET hive.exec.dynamic.partition.mode  = nonstrict;
SET hive.exec.max.dynamic.partitions  = 1000;
SET hive.exec.max.dynamic.partitions.pernode = 200;
SET hive.tez.container.size           = 1536;
SET hive.tez.java.opts                = -Xmx1228m;
SET hive.auto.convert.join            = true;
SET hive.auto.convert.join.noconditionaltask.size = 100000000;
SET hive.exec.reducers.bytes.per.reducer = 134217728;

DROP TABLE IF EXISTS fact_meter_readings_spark;

CREATE EXTERNAL TABLE fact_meter_readings_spark (
    building_id      INT,
    meter            TINYINT,
    reading_ts       TIMESTAMP,
    meter_reading    DOUBLE,
    site_id          INT,
    primary_use      STRING,
    square_feet      INT,
    year_built       INT,
    air_temperature  DOUBLE,
    dew_temperature  DOUBLE,
    wind_speed       DOUBLE
)
PARTITIONED BY (year SMALLINT, month TINYINT)
STORED AS ORC
LOCATION '/user/hive/spark_consumable/fact_meter_readings'
TBLPROPERTIES ('orc.compress'='SNAPPY');

INSERT OVERWRITE TABLE fact_meter_readings_spark
PARTITION (year, month)
SELECT building_id, meter, reading_ts, meter_reading,
       site_id, primary_use, square_feet, year_built,
       air_temperature, dew_temperature, wind_speed,
       year, month
FROM fact_meter_readings;

SELECT COUNT(*) AS spark_table_rows FROM fact_meter_readings_spark;
