# Garden sensor guide

This guide explains how to set up the garden sensors, read their
values, and fix the most common problems.

## Before you start

You need:

- a base station with a network cable
- one or more sensors (up to 24 for each base station)
- two AA batteries for every sensor
- a computer on the same network

Charge the batteries first. A weak battery is the most common reason
for a sensor that connects once and then goes quiet.

## Set up the base station

1. Connect the base station to your router with the cable.
2. Plug in the power supply and wait for the green light.
3. Open the address printed under the base station in a browser.
4. Choose a name and a password for the garden.

The light blinks while the base station updates itself. This can take
ten minutes the first time, so don't unplug it.

## Add a sensor

1. Open the cover and put in the batteries.
2. Press the round button until the light turns blue.
3. In the browser, choose **Add sensor** and pick it from the list.
4. Give the sensor a name, such as `tomatoes` or `north-bed`.

Push the sensor into the soil up to the line on its side. Keep it at
least one meter from metal fences, which weaken the signal.

## Read the values

| Value       | Good range | What to do outside it          |
|-------------|------------|--------------------------------|
| Moisture    | 30 to 60   | water more, or less            |
| Temperature | 10 to 28   | cover the bed, or give shade   |
| Light       | 40 to 90   | move the pot (or trim a hedge) |

Values arrive every fifteen minutes. The base station keeps them for
a year, and you can export them as a spreadsheet at any time.

### Alerts

An alert is sent when a value stays outside its range for an hour.
To change the range of one sensor:

```
garden set tomatoes --moisture 35:65
garden set tomatoes --alert-after 90m
garden show tomatoes
```

Alerts are paused at night, unless the temperature drops below zero.

## Fix common problems

**The sensor doesn't appear in the list.** Move it closer to the base
station, then hold the round button for five seconds. If the light
turns red, replace the batteries (both of them) and try again.

**The values never change.** The sensor probably has dirt on its
contacts. Pull it out, wipe the metal tip with a dry cloth, and push
it back in a slightly different place.

**The base station shows a red light.** It has lost the network. Check
the cable first, then restart the router. The sensors keep the last
two days of values and send them once the network returns.

## Look after the sensors

Clean the sensors at the end of the season and take out the batteries.
Store them in a dry place, because frost damages the seals. In spring,
add them again with the same names to keep their history.

## Get help

Ask in the forum, and include the version shown at the bottom of the
settings page. Please search the forum before you ask, since most
questions about batteries and signal strength have an answer there.
