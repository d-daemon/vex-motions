"""Read sensor readings from CSV files and print a daily report."""

import argparse
import csv
import statistics
from collections import defaultdict
from dataclasses import dataclass, field
from pathlib import Path

LOWEST, HIGHEST = -40.0, 60.0
COLUMNS = ("station", "day", "temperature")


@dataclass
class Station:
    name: str
    readings: list = field(default_factory=list)
    skipped: int = 0

    def add(self, day, temperature):
        if LOWEST <= temperature <= HIGHEST:
            self.readings.append((day, temperature))
        else:
            self.skipped += 1

    def by_day(self):
        days = defaultdict(list)
        for day, temperature in self.readings:
            days[day].append(temperature)
        return dict(sorted(days.items()))

    @property
    def average(self):
        if not self.readings:
            return None
        return statistics.mean(value for _, value in self.readings)


def read_rows(path):
    # Files from the older loggers start with a byte order mark.
    with path.open(newline="", encoding="utf-8-sig") as handle:
        reader = csv.DictReader(handle)
        found = reader.fieldnames
        missing = [name for name in COLUMNS if name not in found]
        if missing:
            raise ValueError(f"{path.name} has no {', '.join(missing)}")
        yield from reader


def load(paths):
    stations = {}
    for path in paths:
        for row in read_rows(path):
            name = row["station"].strip().lower()
            station = stations.setdefault(name, Station(name))
            try:
                station.add(row["day"], float(row["temperature"]))
            except ValueError:
                station.skipped += 1
    return stations


def bar(value, low, high, width=30):
    if high == low:
        return "#" * width
    filled = round((value - low) / (high - low) * width)
    return "#" * filled + "." * (width - filled)


def summarize(station):
    lines = [station.name.title()]
    days = station.by_day()
    averages = {day: statistics.mean(v) for day, v in days.items()}
    if not averages:
        return lines + ["  no usable readings"]

    low, high = min(averages.values()), max(averages.values())
    for day, average in averages.items():
        chart = bar(average, low, high)
        lines.append(f"  {day}  {average:6.1f}  {chart}")
    if station.skipped:
        lines.append(f"  skipped {station.skipped} bad readings")
    return lines


def parse_arguments(arguments=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("files", nargs="+", type=Path)
    parser.add_argument("--station", help="show only this station")
    parser.add_argument("--sort", choices=("name", "average"))
    return parser.parse_args(arguments)


def main():
    options = parse_arguments()
    stations = load(options.files)
    chosen = list(stations.values())
    if options.station:
        chosen = [s for s in chosen if s.name == options.station]
    if options.sort == "average":
        chosen.sort(key=lambda s: s.average or LOWEST, reverse=True)
    else:
        chosen.sort(key=lambda s: s.name)

    for station in chosen:
        print("\n".join(summarize(station)))
        print()


if __name__ == "__main__":
    main()
