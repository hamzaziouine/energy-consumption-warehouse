# Dataset ASHRAE - Great Energy Predictor III

Ce repertoire doit contenir les CSV bruts du challenge Kaggle ASHRAE.

## Telechargement

Source : https://www.kaggle.com/competitions/ashrae-energy-prediction/data

Fichiers attendus dans ce dossier :

| Fichier Kaggle | Fichier attendu par le pipeline | Volume approx. |
|----------------|----------------------------------|----------------|
| `train.csv` | renomme automatiquement en `meter_readings.csv` par `00_hdfs_setup.sh` | ~400 MB, 20,2 M lignes |
| `building_metadata.csv` | identique | ~100 KB, 1 449 lignes |
| `weather_train.csv` | identique | ~10 MB, ~140 k lignes |

## Telechargement via interface web

1. Se connecter sur Kaggle (creer un compte si besoin).
2. Sur la page du challenge, cliquer sur "Rules" et accepter les conditions (obligatoire pour download).
3. Cliquer sur "Download All" en bas de la page Data, recuperer `ashrae-energy-prediction.zip` (~2,5 GB compresse).
4. Decompresser dans ce repertoire et garder uniquement les 3 fichiers ci-dessus.

## Telechargement via Kaggle CLI

```bash
# Une seule fois : installer + configurer
pip install --user kaggle
mkdir -p ~/.kaggle && mv kaggle.json ~/.kaggle/ && chmod 600 ~/.kaggle/kaggle.json

# Download (apres avoir accepte les rules dans le navigateur)
cd /path/to/project/data
kaggle competitions download -c ashrae-energy-prediction
unzip ashrae-energy-prediction.zip
rm ashrae-energy-prediction.zip
```

## Notes sur le contenu

- `train.csv` contient les relevés horaires 2016-2017 (avec les premiers mois de 2018 inclus dans certaines versions de l'export). Le `weather_train.csv` couvre la meme periode.
- Le pipeline traite l'integralite du fichier `train.csv` (renomme `meter_readings.csv`), sans sampling.
- Les fichiers `test.csv`, `weather_test.csv` et `sample_submission.csv` du challenge Kaggle ne sont PAS utilises dans ce projet (ils servent uniquement pour la competition Kaggle, pas pour l'analyse predictive interne).
