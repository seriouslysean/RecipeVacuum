#!/usr/bin/env python3
"""Cleans a player's RecipeVacuum.lua save into tables: finds.csv, sightings.csv, sessions.csv, events.csv and issues.txt.

The save is parsed as data and never run. Character marks become me-1, me-2, and each name the save or its path holds
name-1, name-2; no GUID or known name is written.
  tools/report.py SAVE OUT_DIR LABEL     LABEL names the player in the tables, such as friend-1
"""
import csv
import os
import re
import sys
import time

TOKEN = re.compile(r'\s+|--[^\n]*|"(?:[^"\\]|\\.)*"|-?(?:0x[0-9a-fA-F]+|\d+\.?\d*(?:[eE][-+]?\d+)?)|[A-Za-z_]\w*|[{}\[\]=,;]', re.S)
HEAD = re.compile(r"(?:(\d{4}-\d\d-\d\d) )?(\d\d:\d\d:\d\d) ([a-z][a-z ]*?)(?= [a-z_0-9]+=|$)")
ESCAPES = {"n": "\n", "t": "\t", "r": "\r", '"': '"', "\\": "\\"}


def unquote(text):
    return re.sub(r"\\(\d{1,3}|.)", lambda m: chr(int(m[1])) if m[1].isdigit() else ESCAPES.get(m[1], m[1]), text[1:-1], flags=re.S)


def parse(text):
    tokens, at = [], 0
    while at < len(text):
        found = TOKEN.match(text, at)
        if not found:
            raise ValueError("not a saved-variables file at byte %d: %r" % (at, text[at : at + 20]))
        at = found.end()
        token = found[0]
        if not token.isspace() and not token.startswith("--"):
            tokens.append(token)
    place = 0

    def take(want=None):
        nonlocal place
        token = tokens[place]
        if want and token != want:
            raise ValueError("expected %s, got %s" % (want, token))
        place += 1
        return token

    def value():
        token = take()
        if token == "{":
            table, index = {}, 1
            while tokens[place] != "}":
                if tokens[place] == "[":
                    take()
                    key = value()
                    take("]")
                    take("=")
                    table[key] = value()
                else:
                    table[index] = value()
                    index += 1
                if tokens[place] in ",;":
                    take()
            take("}")
            return table
        if token[0] == '"':
            return unquote(token)
        if token in ("true", "false", "nil"):
            return {"true": True, "false": False, "nil": None}[token]
        if re.match(r"-?\d", token):
            return float(token) if re.search(r"[.eE]", token) and not token.startswith("0x") else int(token, 0)
        raise ValueError("unexpected %s" % token)

    out = {}
    while place < len(tokens):
        name = take()
        take("=")
        out[name] = value()
    return out


FIELDS = {"kind", "npc", "object", "container", "fishing", "zone", "quest", "faction", "skill", "cost", "price", "limited", "spellID", "choice",
          "finisher", "giverItem", "map", "x", "y", "area", "instance", "count", "seen", "build", "rev", "at",
          "finderClass", "finderRace", "finderLevel", "finderSkills", "interface", "version", "missed"}


def gathered_key(entry):
    """The key a working build keeps what it gathered of a find under (Gather.lua, SourceKey)."""
    for field in ("quest", "npc", "object", "container", "fishing", "zone", "instance"):
        if entry.get(field) is not None:
            key = "%s %s %d" % (entry.get("kind"), field, entry[field])
            if entry.get("kind") != "drop":
                return key
            return key + " map %s area %s instance %s" % tuple("nil" if entry.get(place) is None else entry[place] for place in ("map", "area", "instance"))
    return str(entry.get("kind"))


def main(path, out, label):
    with open(path, encoding="utf-8", errors="replace") as handle:
        db = parse(handle.read()).get("RecipeVacuumDB")
    if not isinstance(db, dict):
        sys.exit("no RecipeVacuumDB in " + path)
    os.makedirs(out, exist_ok=True)
    issues, now = [], time.time()

    npcs, objects = db.get("npcs") or {}, db.get("objects") or {}
    finds, seen_keys = [], set()
    # From schema 32 a working build's save holds count, build and finder here, and a player's save does not hold them.
    gathered = (db.get("devFinds") or {}).get("sources") or {}
    # Only a save below schema 32 holds a shared layer. A later one has friends' finds as texts, which are not the player's.
    for layer in ("found", "shared"):
        for bucket in ("recipes", "items"):
            for number, entries in ((db.get(layer) or {}).get(bucket) or {}).items():
                for entry in entries.values():
                    where = "%s %s %s" % (layer, bucket, number)
                    for field in set(entry) - FIELDS:
                        issues.append("%s: unknown field %s" % (where, field))
                    if layer == "found":
                        entry = {**(gathered.get(gathered_key(entry)) or {}).get(number, {}), **entry}
                    source = next(((f, entry[f]) for f in ("npc", "object", "container", "fishing", "zone", "quest", "instance") if entry.get(f) is not None), (None, None))
                    if entry.get("kind") == "quest":
                        source = ("quest", entry.get("quest"))
                    key = (layer, bucket, number, entry.get("kind"), source, entry.get("map"), entry.get("area"), entry.get("instance"))
                    if source[0] is None:
                        issues.append(where + ": no source")
                    if key in seen_keys:
                        issues.append("%s: duplicate of %s %s" % (where, entry.get("kind"), source))
                    seen_keys.add(key)
                    x, y = entry.get("x"), entry.get("y")
                    if (x is None) != (y is None) or any(v is not None and not 0 <= v <= 1 for v in (x, y)):
                        issues.append("%s: bad position %s %s" % (where, x, y))
                    if entry.get("seen") and entry["seen"] > now + 86400:
                        issues.append("%s: seen in the future" % where)
                    if entry.get("kind") == "drop" and not (entry.get("area") or entry.get("instance") or source[0] in ("container", "fishing")):
                        issues.append("%s: drop without a subzone or dungeon" % where)
                    name = ""
                    if source[0] in ("npc", "object"):
                        name = ((npcs if source[0] == "npc" else objects).get(source[1]) or {}).get("name") or ""
                        if not name:
                            issues.append("%s: %s %s has no name" % (where, *source))
                    finds.append([label, layer, bucket, number, entry.get("kind"), source[0], source[1], name, entry.get("map"), entry.get("area"),
                                  entry.get("instance"), x, y, entry.get("count"), entry.get("seen"), entry.get("build"),
                                  entry.get("finderClass"), entry.get("finderRace"), entry.get("finderLevel"), entry.get("finderSkills")])
    sightings = []
    met = db.get("met") or {}
    for bucket in ("recipes", "items"):
        for number, level in (met.get(bucket) or {}).items():
            sightings.append([label, bucket, number, level])

    def line_fields(line):
        pairs = re.findall(r'([a-z_0-9]+)=("(?:[^"\\]|\\.)*"|\S*)', line)
        return {key: (unquote(value) if value.startswith('"') else value) for key, value in pairs}

    sessions, events, current = [], [], {}
    # The log holds one text a session, an entry's own further lines starting with a tab; an older save's holds one line each.
    texts = db.get("log") or db.get("devLog") or {}
    lines = [line for k in sorted(k for k in texts if isinstance(k, int)) for line in re.split(r"\n(?!\t)", texts[k])]
    log = dict(enumerate(lines))
    numbers = range(len(lines))
    # The save keys characters by number (docs/data.md, "Characters"), so names come only from the log, where the toolkit
    # writes a player's name under character and a share line's name or target, and the WTF folders around the file:
    # Account/ACCOUNT/REALM/NAME-REALM. The addon's own lines use name and target for NPCs and loot.
    found = []
    for number in numbers:
        fields, head = line_fields(log[number]), HEAD.match(log[number])
        found.append(fields.get("character"))
        if head and head[3].startswith("share "):
            found += [fields.get("name"), fields.get("target")]
    parts = os.path.abspath(path).split(os.sep)
    if "Account" in parts[:-2]:
        account = os.sep.join(parts[: parts.index("Account") + 2])
        found.append(os.path.basename(account))
        for realm in sorted(os.listdir(account)):
            folder = os.path.join(account, realm)
            if os.path.isdir(folder) and realm != "SavedVariables":
                found += [realm] + sorted(name for name in os.listdir(folder) if os.path.isdir(os.path.join(folder, name)))
    names = {}
    for name in found:
        # Placeholders and bare numbers are not names; an account folder may hold digits and is one.
        if not name or re.fullmatch(r"me(-\d+)?|peer-\d+|name-\d+|\?|-|<.*>|\d+", name):
            continue
        alias = names.setdefault(name.casefold(), "name-%d" % (len(set(names.values())) + 1))
        names.setdefault(name, alias)
        # Each part of a joined NAME-REALM or a multi-word name is replaced on its own too.
        for part in re.split(r"[\s-]+", name):
            if len(part) > 1 and not part.isdigit():
                names.setdefault(part.casefold(), alias)
                names.setdefault(part, alias)
    # Whole tokens only: anything but a letter or digit, "_" included, is a boundary, so "Ann" stays in "Annals".
    # A name of three letters or fewer is matched the same way: dropping it would leak it.
    # Any letter case: a log line may hold a name in capitals or lower case.
    named = re.compile(r"(?<![^\W_])(%s)(?![^\W_])" % "|".join(map(re.escape, sorted(names, key=len, reverse=True))), re.IGNORECASE) if names else None

    def alias_of(match):
        # Case folding is not one to one in every script, so a match the fold misses is compared name by name.
        return names.get(match.casefold()) or next(
            (alias for name, alias in names.items() if re.fullmatch(re.escape(name), match, re.IGNORECASE)), "name")

    def scrub(text):
        return named.sub(lambda m: alias_of(m[1]), text) if named and isinstance(text, str) else text

    for number in numbers:
        line = scrub(re.sub(r"Player-[0-9]+-[0-9A-Fa-f]+", "player", log[number]))
        if not line:
            continue
        head = HEAD.match(line)
        if not head:
            events.append([label, "", "", "other", line])
            continue
        day, clock, event = head.groups()
        fields = line_fields(line[head.end():])
        if event == "session" or event == "perf session":
            current = {"day": day, "clock": clock, "event": event, **fields}
        if event == "cpu" and current:
            sessions.append([label, current.get("day"), clock, current.get("event"), current.get("build"), current.get("character"), current.get("level")]
                            + [fields.get(f) for f in ("avg_ms", "peak_ms", "over_1ms", "over_5ms", "over_10ms")])
        events.append([label, current.get("day") or day, clock, event, " ".join("%s=%s" % pair for pair in fields.items())])

    for name, header, rows in (
        ("finds", "player layer bucket id kind source source_id source_name map area instance x y count seen build finder_class finder_race finder_level finder_skills", finds),
        ("sightings", "player bucket id level", sightings),
        ("sessions", "player day clock event build character level avg_ms peak_ms over_1ms over_5ms over_10ms", sessions),
        ("events", "player day clock event fields", events),
    ):
        with open(os.path.join(out, name + ".csv"), "w", newline="", encoding="utf-8") as handle:
            writer = csv.writer(handle)
            writer.writerow(header.split())
            # The first cell is the label given on the command line: it is kept as typed.
            writer.writerows(row[:1] + [scrub(cell) for cell in row[1:]] for row in rows)
    with open(os.path.join(out, "issues.txt"), "w", encoding="utf-8") as handle:
        handle.write("".join(sorted(scrub(line) + "\n" for line in issues)))
    print("Names in free text can only be removed when the save names its characters.")
    print("finds %d, sightings %d, sessions %d, log lines %d, issues %d, characters %d" % (
        len(finds), len(sightings), len(sessions), len(events), len(issues), db.get("characters") or 0))


if __name__ == "__main__":
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    main(*sys.argv[1:])
