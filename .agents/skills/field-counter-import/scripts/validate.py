"""Check Field Counter v1 documents without changing them."""
import argparse
import json
import math
import sys
from datetime import date
from pathlib import Path

from jsonschema import Draft202012Validator, FormatChecker, ValidationError
from jsonschema.validators import extend

SCHEMA = Path(__file__).resolve().parents[4] / "schemas/v1/library.schema.json"
MAX_TOTAL = 9_007_199_254_740_991

# Dart expects int values for goals and counts, while JSON Schema accepts 1.0.
Validator = extend(
    Draft202012Validator,
    type_checker=Draft202012Validator.TYPE_CHECKER.redefine(
        "integer", lambda checker, value: type(value) is int
    ),
)


def unique_pairs(items):
    result = {}
    for key, value in items:
        if key in result:
            raise ValueError(f"duplicate JSON key {key!r}")
        result[key] = value
    return result


def finite(token):
    number = float(token)
    if not math.isfinite(number):
        raise ValueError("nonfinite number")
    return number


def groups(data):
    if "collection" in data:
        book = data["collection"]
        rows = (x for chapter in book["chapters"] for x in chapter["exercises"])
        yield book["title"], book.get("id"), None, rows
    else:
        for folder in data.get("folders", [data]):
            yield folder["folder"], folder.get("folderId"), folder.get("parentId"), folder["exercises"]


def unique(seen, value, field):
    if value is None:
        return
    if value in seen:
        raise ValueError(f"duplicate {field} {value!r}")
    seen.add(value)


def validate(raw, validator):
    data = json.loads(raw, object_pairs_hook=unique_pairs, parse_float=finite,
                      parse_constant=finite)
    validator.validate(data)
    if "backupVersion" in data:
        raise ValueError("backup documents are not library imports")
    if type(data["schemaVersion"]) is not int:
        raise ValueError("schemaVersion must be an integer")
    if sum(k in data for k in ("folder", "folders", "collection")) != 1:
        raise ValueError("choose one library structure")
    ids, names = set(), set()
    count = 0
    today = date.today()
    parents = {}
    references = set()
    for folder, identifier, parent, rows in groups(data):
        if parent is not None:
            if "folders" not in data:
                raise ValueError("parentId requires a folders packet")
            references.add(parent)
        if identifier is not None:
            parents[identifier] = parent
        unique(names, (parent, folder.strip()), "folder")
        unique(ids, identifier, "id")
        titles = set()
        for row in rows:
            count += 1
            unique(titles, row["title"].strip(), "exercise in " + folder)
            unique(ids, row.get("id"), "id")
            history = row.get("history", {})
            if any(date.fromisoformat(k) > today for k in history):
                raise ValueError(f"exercise {count} has future results")
            if sum(history.values()) > MAX_TOTAL:
                raise ValueError(f"exercise {count} exceeds the v1 total limit")
    if references.difference(parents):
        raise ValueError("missing parent folder")
    checked = set()
    for start in parents:
        path = set()
        node = start
        while node is not None and node not in checked:
            if node in path:
                raise ValueError("folder cycle")
            path.add(node)
            node = parents[node]
        checked.update(path)
    return len(names), count


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("files", nargs="+", type=Path)
    args = parser.parse_args()
    schema = json.loads(SCHEMA.read_text(encoding="utf-8"))
    Validator.check_schema(schema)
    validator = Validator(schema, format_checker=FormatChecker())
    failed = False
    for path in args.files:
        try:
            folders, exercises = validate(path.read_text(encoding="utf-8"), validator)
        except (OSError, ValueError, ValidationError, RecursionError) as error:
            failed = True
            if isinstance(error, ValidationError):
                reason = f"{error.json_path}: {error.message}"
            else:
                reason = str(error)
            print(f"{path}: {reason}", file=sys.stderr)
        else:
            print(f"{path}: OK ({folders} folders, {exercises} exercises)")
    return int(failed)


if __name__ == "__main__":
    sys.exit(main())
