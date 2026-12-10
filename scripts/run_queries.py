"""Выполняет все запросы из queries/ в PostgreSQL и сохраняет результаты в results/*.md."""
import os
import re
from pathlib import Path

import pandas as pd
import psycopg2

ROOT = Path(__file__).resolve().parent.parent
MAX_ROWS = 10

DSN = dict(
    host=os.getenv("PGHOST", "localhost"),
    port=int(os.getenv("PGPORT", "5433")),
    dbname=os.getenv("PGDATABASE", "olist"),
    user=os.getenv("PGUSER", "analyst"),
    password=os.getenv("PGPASSWORD", "analyst"),
)


def fmt(v) -> str:
    if v is None or (isinstance(v, float) and pd.isna(v)):
        return ""
    if isinstance(v, float) and v.is_integer() and abs(v) >= 1000:
        return f"{int(v):,}".replace(",", " ")
    return str(v)


def comment(sql: str, key: str) -> str | None:
    m = re.search(rf"^--\s*{key}:\s*(.+(?:\n--\s{{3,}}.+)*)", sql, re.M)
    return re.sub(r"\n--\s+", " ", m.group(1)).strip() if m else None


def to_markdown(df: pd.DataFrame) -> str:
    cols = [str(c) for c in df.columns]
    lines = ["| " + " | ".join(cols) + " |", "|" + "|".join("---" for _ in cols) + "|"]
    for row in df.itertuples(index=False):
        cells = [fmt(v) for v in row]
        lines.append("| " + " | ".join(cells) + " |")
    return "\n".join(lines)


def sql_body(sql: str) -> str:
    """SQL без служебных комментариев заголовка (они уже вынесены в текст)."""
    lines = sql.strip().splitlines()
    while lines and lines[0].startswith("--"):
        lines.pop(0)
    return "\n".join(lines)


def main() -> None:
    out_dir = ROOT / "results"
    out_dir.mkdir(exist_ok=True)
    sections: list[str] = []
    with psycopg2.connect(**DSN) as conn:
        for path in sorted((ROOT / "queries").glob("*.sql")):
            sql = path.read_text(encoding="utf-8")
            question = comment(sql, "Вопрос")
            approach = comment(sql, "Подход")
            conclusion = comment(sql, "Вывод")
            rows = re.search(r"^--\s*rows:\s*(\d+)", sql, re.M)
            limit = int(rows.group(1)) if rows else MAX_ROWS
            df = pd.read_sql_query(sql, conn)
            total = len(df)
            md = [f"# {path.stem}", ""]
            md += [f"**Вопрос:** {question}", ""]
            md += [f"Строк в результате: {total}" + (f" (показаны первые {limit})" if total > limit else ""), ""]
            table = to_markdown(df.head(limit))
            md.append(table)
            (out_dir / f"{path.stem}.md").write_text("\n".join(md) + "\n", encoding="utf-8")
            title = path.stem.split("_", 1)
            sections.append("\n".join([
                f"### {int(title[0])}. {question}", "",
                f"Файл: [`queries/{path.name}`](queries/{path.name}) · Подход: {approach}", "",
                "<details><summary>SQL</summary>", "", "```sql", sql_body(sql), "```", "", "</details>", "",
                f"Результат ({'первые ' + str(limit) + ' из ' + str(total) if total > limit else str(total)} строк):", "",
                table, "",
                f"**Вывод:** {conclusion}", "",
            ]))
            print(f"OK  {path.name}: {total} строк")
    template = (ROOT / "docs" / "README.template.md").read_text(encoding="utf-8")
    (ROOT / "README.md").write_text(template.replace("{{QUERIES}}", "\n".join(sections)), encoding="utf-8")
    print("README.md обновлён")


if __name__ == "__main__":
    import warnings
    warnings.filterwarnings("ignore", category=UserWarning)  # pandas предупреждает о не-SQLAlchemy соединении
    main()
