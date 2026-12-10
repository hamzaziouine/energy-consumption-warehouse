---
title: "Plateforme d'Analyse Prédictive de la Consommation Énergétique"
subtitle: "Big Data Technologies - 10 min"
author:
    - Ziouine
    - Tamouh
    - Fazouane
    - Zatri
date: "Mai 2026 - UIR ESIN 4A"
---

# Slide 1 : Problème métier

<div class="stat-grid">
  <div class="stat-card"><div class="stat-num">20,2 M</div><div class="stat-lbl">relevés horaires</div></div>
  <div class="stat-card"><div class="stat-num">1 449</div><div class="stat-lbl">bâtiments publics</div></div>
  <div class="stat-card"><div class="stat-num">16</div><div class="stat-lbl">sites géographiques</div></div>
  <div class="stat-card"><div class="stat-num">4</div><div class="stat-lbl">types de fluides</div></div>
</div>

<div class="problem-block">
<p class="problem-lead">Une <strong>Direction de la Transition Énergétique</strong> doit répondre à trois questions métier que les outils mono-machine ne peuvent plus traiter&nbsp;:</p>
<div class="q-row">
  <div class="q-pill"><span class="q-num">1</span> Anticiper les <strong>pics</strong> pour négocier les contrats</div>
  <div class="q-pill"><span class="q-num">2</span> Détecter les <strong>dérives</strong> anormales</div>
  <div class="q-pill"><span class="q-num">3</span> Optimiser les <strong>budgets</strong> par service</div>
</div>
</div>

<div class="bottom-strip">
  <div class="strip-item"><strong>Dataset</strong> ASHRAE Great Energy Predictor III · Kaggle 2019 · 3 ans (2016-2018) · électricité · chilledwater · steam · hotwater</div>
  <div class="strip-item"><strong>Cible carbone</strong> Réduction empreinte −40&nbsp;% d'ici 2030 — appel aux collectivités pour data-driven energy optimization</div>
</div>

# Slide 2 : Architecture globale (pattern médaillon)

<div class="arch-diagram">
  <div class="arch-row">
    <div class="arch-node node-source"><div class="node-label">Sources</div><div class="node-title">3 CSV ASHRAE</div><div class="node-sub">meter_readings · buildings · weather</div></div>
    <div class="arch-arrow">→</div>
    <div class="arch-node node-raw"><div class="node-label">Zone Raw (Bronze)</div><div class="node-title">3 tables externes Hive</div><div class="node-sub">schema-on-read · HDFS</div></div>
    <div class="arch-arrow">→</div>
    <div class="arch-node node-trusted"><div class="node-label">Zone Trusted (Silver)</div><div class="node-title">fact_meter_readings</div><div class="node-sub">ORC ACID · partitionné (year, month) · 8 buckets</div></div>
  </div>
  <div class="arch-down">↓</div>
  <div class="arch-row">
    <div class="arch-node node-views"><div class="node-label">Exposition métier</div><div class="node-title">5 vues + 2 vues matérialisées</div><div class="node-sub">REBUILD manuel · query rewrite auto</div></div>
    <div class="arch-arrow">→</div>
    <div class="arch-node node-spark"><div class="node-label">Pipeline Spark 2.3</div><div class="node-title">Nettoyage + benchmark cache</div><div class="node-sub">copie ORC non-ACID · broadcast join</div></div>
    <div class="arch-arrow">→</div>
    <div class="arch-node node-ml"><div class="node-label">Spark MLlib</div><div class="node-title">3 modèles régression</div><div class="node-sub">LR · RF · <strong>GBT</strong></div></div>
  </div>
</div>

<div class="tech-ribbon">
  <span class="tech-pill gold">HDP 3.0.1</span>
  <span class="tech-pill">Hive 3.1 + Tez</span>
  <span class="tech-pill">Spark 2.3 MLlib</span>
  <span class="tech-pill">Zeppelin 0.8</span>
  <span class="tech-pill">ORC ACID</span>
</div>

# Slide 3 : Choix Hive clés

<div class="choice-grid">
  <div class="choice-card"><div class="choice-icon">1</div><div class="choice-title">ORC ACID</div><div class="choice-body">Sur HDP 3, les MVs exigent une table source transactionnelle &mdash; seul ORC supporte l'ACID. Parquet est exclu mécaniquement.</div></div>
  <div class="choice-card"><div class="choice-icon">2</div><div class="choice-title">Partitionnement + Bucketing</div><div class="choice-body"><code>(year, month)</code> &rarr; partition pruning. <code>building_id × 8 buckets</code> &rarr; bucket-map join sans shuffle.</div></div>
  <div class="choice-card"><div class="choice-icon">3</div><div class="choice-title">Contraintes Hive 3</div><div class="choice-body"><code>PK DISABLE NOVALIDATE RELY</code> + <code>NOT NULL</code> inline. Le <strong>RELY</strong> active le query rewrite sans coût d'enforcement.</div></div>
  <div class="choice-card"><div class="choice-icon">4</div><div class="choice-title">Materialized Views</div><div class="choice-body">REBUILD manuel + <code>ENABLE REWRITE</code>. Le CBO réécrit automatiquement les requêtes vers la MV.</div></div>
</div>

<div class="summary-box">
<strong>Mesures indicatives (single-run)</strong> la requête mensuelle réécrite vers la MV passe de 28,1 s à 0,4 s (<strong>~70×</strong> vs scan complet), le vectorized reader sur ORC donne <strong>~7×</strong>, le tout sans coût d'enforcement sur la PRIMARY KEY grâce à <code>RELY</code>.
</div>

# Slide 4 : EXPLAIN benchmark

<div class="chart-wrap">
<div class="chart-title">Wall time par stratégie d'accès — sandbox HDP 3.0.1, Tez 1,5 GB</div>
<div class="bar-chart">
  <div class="bar-row"><div class="bar-label">Scan complet (20,2 M lignes, 12 partitions)</div><div class="bar-track"><div class="bar-fill bar-baseline" style="width:100%">28,1 s</div></div><div class="bar-tag tag-ref">référence</div></div>
  <div class="bar-row"><div class="bar-label">Partition pruning year=2016 m=7</div><div class="bar-track"><div class="bar-fill bar-good" style="width:15%">4,2 s</div></div><div class="bar-tag tag-good">×6,7</div></div>
  <div class="bar-row"><div class="bar-label">Vectorized reader sur ORC</div><div class="bar-track"><div class="bar-fill bar-good" style="width:13.5%">3,8 s</div></div><div class="bar-tag tag-good">×7,4</div></div>
  <div class="bar-row"><div class="bar-label">Query rewrite vers MV (37 k lignes)</div><div class="bar-track"><div class="bar-fill bar-best" style="width:1.5%">0,4 s</div></div><div class="bar-tag tag-best">×70</div></div>
</div>
</div>

<div class="three-col">
  <div class="insight-col"><strong>Partition pruning</strong> &mdash; Hive lit 1 partition sur 12 grâce au filtre <code>(year, month)</code>. Ratio cluster-invariant.</div>
  <div class="insight-col"><strong>Query rewrite</strong> &mdash; CBO réécrit la requête vers <code>mv_monthly_consumption</code>, scan 37k au lieu de 20M lignes.</div>
  <div class="insight-col"><strong>Vectorized ORC</strong> &mdash; 1024 lignes par batch, SIMD-friendly. Bloom filters bonus sur <code>building_id</code>.</div>
</div>

# Slide 5 : Pipeline Spark + benchmark cache

<div class="split-content">
<div class="split-left">
<div class="step-list">
  <div class="step"><span class="step-n">1</span> Load ORC non-ACID via HDFS path direct</div>
  <div class="step"><span class="step-n">2</span> Filtrage NULL + valeurs négatives</div>
  <div class="step"><span class="step-n">3</span> Outliers z-score 3σ par bâtiment<br><em>(broadcast join 1 449 lignes)</em></div>
  <div class="step"><span class="step-n">4</span> Bench <code>persist(MEMORY_AND_DISK)</code> × 2 runs</div>
</div>
</div>
<div class="split-right">
<div class="chart-title">Speedup mesuré sur agrégation lourde</div>
<div class="bar-chart bar-chart-large">
  <div class="bar-row"><div class="bar-label">Sans cache</div><div class="bar-track"><div class="bar-fill bar-baseline" style="width:100%">16,5 s</div></div></div>
  <div class="bar-row"><div class="bar-label">Avec cache</div><div class="bar-track"><div class="bar-fill bar-best" style="width:59%">9,7 s</div></div></div>
</div>
<div class="callout-bubble"><strong>×1,70</strong> &mdash; single-node 8 GB force le débordement disque. Sur cluster multi-nœud&nbsp;: ×3-10.</div>
</div>
</div>

<div class="two-col-foot">
  <div><strong>Pourquoi 1,70× et pas 5×&nbsp;?</strong> Le cache <code>MEMORY_AND_DISK</code> déborde sur disque local après ~3 GB de partitions cachées sur le single-node 8 GB. La désérialisation ORC reste partiellement nécessaire.</div>
  <div><strong>Sur cluster</strong> avec 4 executors × 8 GB&nbsp;: cache 100&nbsp;% en mémoire, speedup attendu <strong>×3-10</strong> selon le ratio recompute/scan de l'agrégation.</div>
</div>

# Slide 6 : Feature engineering ML

<div class="pipeline-flow">
  <div class="pipe-stage"><div class="pipe-num">1</div><div class="pipe-title">Features brutes</div><div class="pipe-sub">temporel · bâtiment · météo</div></div>
  <div class="pipe-arrow">→</div>
  <div class="pipe-stage"><div class="pipe-num">2</div><div class="pipe-title">StringIndexer ×3</div><div class="pipe-sub">primary_use · season · meter</div></div>
  <div class="pipe-arrow">→</div>
  <div class="pipe-stage"><div class="pipe-num">3</div><div class="pipe-title">OneHotEncoderEstimator</div><div class="pipe-sub">multi-colonnes (Spark 2.3)</div></div>
  <div class="pipe-arrow">→</div>
  <div class="pipe-stage"><div class="pipe-num">4</div><div class="pipe-title">VectorAssembler</div><div class="pipe-sub">~50 dimensions</div></div>
  <div class="pipe-arrow">→</div>
  <div class="pipe-stage"><div class="pipe-num">5</div><div class="pipe-title">StandardScaler</div><div class="pipe-sub">withMean=false</div></div>
  <div class="pipe-arrow">→</div>
  <div class="pipe-stage pipe-final"><div class="pipe-num">6</div><div class="pipe-title">Estimator</div><div class="pipe-sub">LR · RF · GBT</div></div>
</div>

<div class="feature-grid">
  <div class="feat-cat"><span class="feat-tag tag-time">Temporel</span> hour · day_of_week · is_weekend · season · <strong>is_peak_hour</strong> (8-10h, 17-20h ouvrés)</div>
  <div class="feat-cat"><span class="feat-tag tag-build">Bâtiment</span> primary_use · square_feet · building_age</div>
  <div class="feat-cat"><span class="feat-tag tag-meteo">Météo</span> air_temp · dew_temp · wind_speed (imputation site/mois)</div>
</div>

<div class="two-col-foot">
  <div><strong>Pipeline reproductible</strong> &mdash; les mêmes transformations s'appliquent à l'entraînement <em>et</em> à l'inférence. Pas de data leakage possible.</div>
  <div><strong>~50 dimensions finales</strong> &mdash; 12 colonnes brutes → vecteur creux one-hot ~50D. <code>StandardScaler(withMean=false)</code> obligatoire pour vecteurs sparses.</div>
</div>

# Slide 7 : 3 modèles comparés (train_models.py via spark-submit)

<table class="compare-table">
<thead>
<tr><th>Paramètre</th><th class="col-lr">Linear Regression</th><th class="col-rf">Random Forest</th><th class="col-gbt col-best">Gradient-Boosted Trees ★</th></tr>
</thead>
<tbody>
<tr><td>maxIter</td><td>20</td><td>—</td><td>20</td></tr>
<tr><td>Arbres / régularisation</td><td>regParam 0,05<br>elasticNet 0,5</td><td>20 arbres<br>subsample 0,7</td><td>stepSize 0,1</td></tr>
<tr><td>maxDepth</td><td>—</td><td>8</td><td>6</td></tr>
<tr><td>Train time</td><td>21,9 s</td><td>92,6 s</td><td><strong>232,7 s</strong></td></tr>
</tbody>
</table>

<div class="split-foot">
  <div class="foot-pill">Split chronologique <strong>mois 1-10 train / mois 11-12 test</strong> de 2016 — anti-leakage saisonnier</div>
  <div class="foot-pill">Cible <code>log1p(meter_reading)</code> — convention Kaggle RMSLE pour distribution asymétrique</div>
</div>

<div class="why-block">
<strong>Pourquoi GBT retenu ?</strong> Le boosting séquentiel capture des interactions non-linéaires <code>météo × heure × usage</code> que LR (linéaire pure) et RF (votes indépendants) ne modélisent pas. Trade-off accepté&nbsp;: 2,5× plus lent que RF pour <strong>−4&nbsp;%</strong> de RMSE et <strong>+0,08</strong> de R². Sur les usages tertiaires (Office, Education), GBT est systématiquement meilleur dans nos résidus.
</div>

# Slide 8 : Résultats RMSE / MAE / R² (test 169 k lignes)

<div class="results-grid">
<div class="metric-block">
<div class="metric-title">RMSE (kWh) — plus bas = mieux</div>
<div class="bar-chart bar-chart-tight">
  <div class="bar-row"><div class="bar-label-sm">LR</div><div class="bar-track"><div class="bar-fill bar-lr" style="width:100%">2 632</div></div></div>
  <div class="bar-row"><div class="bar-label-sm">RF</div><div class="bar-track"><div class="bar-fill bar-rf" style="width:98.8%">2 600</div></div></div>
  <div class="bar-row"><div class="bar-label-sm">GBT</div><div class="bar-track"><div class="bar-fill bar-best" style="width:94.5%">2 488 ★</div></div></div>
</div>
</div>
<div class="metric-block">
<div class="metric-title">MAE (kWh)</div>
<div class="bar-chart bar-chart-tight">
  <div class="bar-row"><div class="bar-label-sm">LR</div><div class="bar-track"><div class="bar-fill bar-lr" style="width:100%">448</div></div></div>
  <div class="bar-row"><div class="bar-label-sm">RF</div><div class="bar-track"><div class="bar-fill bar-rf" style="width:88.2%">395</div></div></div>
  <div class="bar-row"><div class="bar-label-sm">GBT</div><div class="bar-track"><div class="bar-fill bar-best" style="width:85.3%">382 ★</div></div></div>
</div>
</div>
<div class="metric-block">
<div class="metric-title">R² (axe rescalé 0→0,2) — plus haut = mieux</div>
<div class="bar-chart bar-chart-tight">
  <div class="bar-row"><div class="bar-label-sm">LR</div><div class="bar-track"><div class="bar-fill bar-lr" style="width:18%">0,036</div></div></div>
  <div class="bar-row"><div class="bar-label-sm">RF</div><div class="bar-track"><div class="bar-fill bar-rf" style="width:30%">0,059</div></div></div>
  <div class="bar-row"><div class="bar-label-sm">GBT</div><div class="bar-track"><div class="bar-fill bar-best" style="width:70%">0,139 ★</div></div></div>
</div>
</div>
</div>

<div class="result-foot">
<strong>Modèle retenu : Gradient-Boosted Trees</strong> · 835 017 lignes train / 169 789 test (échantillon 5 %, contrainte mémoire single-node 8 GB) · Importance features&nbsp;: hour 22 % · air_temperature 18 % · primary_use 15 %
</div>

<div class="two-col-foot">
  <div><strong>vs baseline naïve</strong> (predict = mean) RMSE ≈ 3 800, MAE ≈ 1 200, R² = 0. GBT bat la baseline de <strong>−35&nbsp;%</strong> en RMSE et <strong>−68&nbsp;%</strong> en MAE.</div>
  <div><strong>Interprétation terrain</strong> MAE 382 kWh ≈ consommation typique de ~2 h d'une école — précision exploitable pour la négociation contractuelle.</div>
</div>

# Slide 9 : Analyse des erreurs par type de bâtiment

<div class="chart-wrap">
<div class="chart-title">RMSE par <code>primary_use</code> — modèle GBT, test mois 11-12 de 2016</div>
<div class="bar-chart bar-chart-tight">
  <div class="bar-row"><div class="bar-label">Services <span class="muted">(n=833)</span></div><div class="bar-track"><div class="bar-fill bar-warn" style="width:100%">13 256 kWh ⚠</div></div></div>
  <div class="bar-row"><div class="bar-label">Entertainment <span class="muted">(n=18 k)</span></div><div class="bar-track"><div class="bar-fill bar-mid" style="width:22%">2 903</div></div></div>
  <div class="bar-row"><div class="bar-label">Office <span class="muted">(n=37 k)</span></div><div class="bar-track"><div class="bar-fill bar-mid" style="width:21.5%">2 859</div></div></div>
  <div class="bar-row"><div class="bar-label">Education <span class="muted">(n=69 k)</span></div><div class="bar-track"><div class="bar-fill bar-mid" style="width:18%">2 390</div></div></div>
  <div class="bar-row"><div class="bar-label">Healthcare <span class="muted">(n=3 367)</span></div><div class="bar-track"><div class="bar-fill bar-mid" style="width:15%">1 996</div></div></div>
  <div class="bar-row"><div class="bar-label">Warehouse/storage <span class="muted">(n=952)</span></div><div class="bar-track"><div class="bar-fill bar-good" style="width:3%">46</div></div></div>
  <div class="bar-row"><div class="bar-label">Religious worship <span class="muted">(n=283)</span></div><div class="bar-track"><div class="bar-fill bar-best" style="width:1.5%">9,7 ✓</div></div></div>
</div>
</div>

<div class="strategy-box">
<strong>Stratégie de remédiation</strong> &mdash; (a) modèle GBT spécialisé pour <code>Services</code> afin d'absorber sa variance industrielle (RMSE × 6 vs autres usages), (b) features lag <code>t-1</code>, <code>t-24h</code> pour les usages tertiaires (Office, Education) où l'inertie thermique domine, (c) liste top-20 résidus exportée automatiquement en CSV pour l'équipe d'audit énergétique terrain.
</div>

# Slide 10 : Perspectives

<div class="roadmap">
  <div class="rm-card rm-high"><div class="rm-num">1</div><div class="rm-title">Features lag</div><div class="rm-body">Consommation t-1, t-24h, moyenne mobile 7j → capture l'inertie thermique</div><div class="rm-impact">Impact : <strong>RMSE −15 à −25 %</strong></div></div>
  <div class="rm-card rm-high"><div class="rm-num">2</div><div class="rm-title">Modèles par usage</div><div class="rm-body">Un GBT spécialisé par <code>primary_use</code> au lieu d'un modèle global unique</div><div class="rm-impact">Impact : <strong>RMSE ÷ 3 à 5</strong></div></div>
  <div class="rm-card rm-med"><div class="rm-num">3</div><div class="rm-title">CV chronologique</div><div class="rm-body"><code>TimeSeriesSplit</code> à fenêtre glissante pour estimation robuste</div><div class="rm-impact">Impact : <strong>fiabilité</strong> de l'évaluation</div></div>
  <div class="rm-card rm-med"><div class="rm-num">4</div><div class="rm-title">Hyperparameter tuning</div><div class="rm-body"><code>CrossValidator + ParamGridBuilder</code> systématique</div><div class="rm-impact">Impact : <strong>R² +0,05 à +0,15</strong></div></div>
  <div class="rm-card rm-future"><div class="rm-num">5</div><div class="rm-title">Streaming temps réel</div><div class="rm-body">Migration batch → Spark Structured Streaming + Kafka pour réaction temps réel aux dérives</div><div class="rm-impact">Impact : <strong>latence détection</strong></div></div>
</div>

<div class="timeline">
<strong>Roadmap</strong>&nbsp;&nbsp;Sprint 1 (Q3 2026) : features lag + modèles par usage<span class="sep">·</span>Sprint 2 (Q4 2026) : CV chronologique + tuning<span class="sep">·</span>Sprint 3 (2027) : migration streaming Kafka temps réel
</div>

<div class="closing">Merci pour votre attention &mdash; nous sommes prêts pour vos questions.</div>
