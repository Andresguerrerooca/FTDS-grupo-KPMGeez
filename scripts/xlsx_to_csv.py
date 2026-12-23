"""
Convierte archivos .xlsx de data/raw/ a CSV UTF-8 para carga en staging (PostgreSQL COPY).
Omite data_dictionary.xlsx para no exportarlo como tabla.

Uso:
    python scripts/xlsx_to_csv.py
    python scripts/xlsx_to_csv.py --input data/raw --output data/raw
"""

from __future__ import annotations

import argparse
from pathlib import Path
import pandas as pd


def convert_xlsx_to_csv(
    input_dir: Path,
    output_dir: Path | None = None,
    encoding: str = "utf-8",
) -> None:
    out_path = output_dir if output_dir else input_dir
    out_path.mkdir(parents=True, exist_ok=True)

    if not input_dir.exists():
        print(f"La carpeta de entrada no existe: {input_dir.resolve()}")
        return

    xlsx_files = sorted(input_dir.glob("*.xlsx"))
    if not xlsx_files:
        print(f"No se encontraron archivos .xlsx en {input_dir.resolve()}")
        return

    for xlsx_file in xlsx_files:
        # Evita exportar por error el diccionario de datos como tabla de staging
        if xlsx_file.name.lower() == "data_dictionary.xlsx":
            print(f"Omitido (documentación): {xlsx_file.name}")
            continue

        xls = pd.ExcelFile(xlsx_file)
        if len(xls.sheet_names) == 1:
            df = pd.read_excel(xls, sheet_name=xls.sheet_names[0], dtype=str)
            csv_file = out_path / f"{xlsx_file.stem}.csv"
            df.to_csv(csv_file, index=False, encoding=encoding)
            print(f"Convertido: {xlsx_file.name} -> {csv_file.name} ({len(df)} filas)")
        else:
            for sheet in xls.sheet_names:
                df = pd.read_excel(xls, sheet_name=sheet, dtype=str)
                csv_file = out_path / f"{xlsx_file.stem}_{sheet}.csv"
                df.to_csv(csv_file, index=False, encoding=encoding)
                print(f"Convertido: {xlsx_file.name} [{sheet}] -> {csv_file.name} ({len(df)} filas)")


def main() -> None:
    default_dir = Path("data/raw")
    parser = argparse.ArgumentParser(
        description="Convierte archivos .xlsx a .csv (UTF-8) para PostgreSQL COPY."
    )
    parser.add_argument(
        "--input",
        type=Path,
        default=default_dir,
        help="Carpeta donde están los .xlsx (por defecto: data/raw).",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=None,
        help="Carpeta de salida para los .csv (por defecto: la misma que --input).",
    )
    parser.add_argument(
        "--encoding",
        type=str,
        default="utf-8",
        help="Codificación de salida (por defecto: utf-8; compatible con PostgreSQL COPY).",
    )
    args = parser.parse_args()
    convert_xlsx_to_csv(args.input, args.output, args.encoding)


if __name__ == "__main__":
    main()
