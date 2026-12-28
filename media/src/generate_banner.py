#!/usr/bin/env python3
"""Generate media/banner.svg, the README banner.

    python3 media/src/generate_banner.py

Standard library only. The picture is a pixel t-rex jumping over the Vim logo.
Both are drawn on one grid of PIXEL-sized squares; edit REX to redraw the t-rex.

Type is drawn as outlines, because GitHub shows README images without web
fonts. The outlines at the end of this file are from Inter 4.1, copyright The
Inter Project Authors (https://github.com/rsms/inter), SIL Open Font License
1.1. Only the characters used here are included.
"""

from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / "banner.svg"

TITLE = ("Vex", "Motions")
TAGLINE = "Learn Vim motions in Rex terminal"

# Dracula, https://draculatheme.com
BACKGROUND, FOREGROUND = "#282A36", "#F8F8F2"
COMMENT, PURPLE, PINK, GREEN = "#6272A4", "#BD93F9", "#FF79C6", "#50FA7B"

W, H = 1280, 396
MARGIN = 48
TOP = 56  # cap line of the title
BASELINE = 296  # of the title
CAPTION = 340  # baseline of the tagline, and the ground

PIXEL = 6
COLUMNS = 80  # width of the picture, in pixels

REX = """
............#########.
...........###########
...........##.########
...........###########
...........###########
...........######.....
...........##########.
..........######......
#.........#####.......
#.......########......
##.....###########....
###...##########.#....
################......
.##############.......
.##############.......
..############........
...###########........
....##########........
...####...####........
..###.......###.......
.##...........#.......
.#............##......
""".split()

EM = 2048
CAP = 1490 / EM  # cap height of Inter, as a share of the type size


def set_type(font, text, x, y, size, colour, tracking=0.0):
    """Set one line of text with its baseline at y. Tracking is in ems."""
    pen, parts = 0, []
    for i, ch in enumerate(text):
        advance, outline = font["glyphs"][ch]
        if outline:
            parts.append(f'<path transform="translate({pen:g} 0)" d="{outline}"/>')
        if i + 1 < len(text):
            pen += advance + font["kerning"].get(text[i:i + 2], 0) + round(tracking * EM)
        else:
            pen += advance
    scale = size / EM
    return (f'<g fill="{colour}" transform="translate({x:.2f} {y:.2f}) '
            f'scale({scale:.5f} -{scale:.5f})">' + "".join(parts) + "</g>")


def pixels(cells, colour):
    """Fill a set of (column, row) cells, joining neighbours in a row into one bar."""
    left, runs = W - MARGIN - COLUMNS * PIXEL, []
    for x, y in sorted(cells, key=lambda c: (c[1], c[0])):
        if runs and runs[-1][1] == y and runs[-1][0] + runs[-1][2] == x:
            runs[-1][2] += 1
        else:
            runs.append([x, y, 1])
    d = "".join(f"M{left + x * PIXEL} {CAPTION + y * PIXEL}h{n * PIXEL}v{PIXEL}h{-n * PIXEL}z"
                for x, y, n in runs)
    return f'<path d="{d}" fill="{colour}"/>'


def block(columns, rows):
    return {(x, y) for x in columns for y in rows}


def around(cells, corners):
    """The cells plus a one-pixel outline, with or without its corner pixels."""
    return {(x + dx, y + dy) for x, y in cells for dx in (-1, 0, 1) for dy in (-1, 0, 1)
            if corners or 0 in (dx, dy)}


def vim_logo():
    """Return (diamond, letters) as cells on a 23 by 23 grid."""
    diamond = {(x, y) for x in range(23) for y in range(23) if abs(x - 11) + abs(y - 11) <= 11}
    v = block(range(3, 10), (4, 5)) | block(range(12, 19), (4, 5)) | block(range(5, 8), range(6, 17))
    for y in range(6, 18):
        v |= {(x, y) for x in range(20 - y, 23 - y) if x >= 5}
    i = {(12, 12)} | block((12,), range(14, 18))
    m = block(range(14, 19), (14,)) | block((14, 16, 18), range(15, 18))
    # The small letters need the fuller outline to stay legible.
    return diamond - around(v, corners=False) - around(i | m, corners=True), v | i | m


def picture():
    """Rows count up from the ground: row -1 stands on it, row 0 is the ground itself."""
    def move(cells, dx, dy):
        return {(x + dx, y + dy) for x, y in cells}

    middle = COLUMNS // 2
    diamond, letters = (move(c, middle - 11, -23) for c in vim_logo())
    rex = {(x, y) for y, row in enumerate(REX) for x, c in enumerate(row) if c == "#"}
    rex = move(rex, middle - 11, -47)

    # The jump: a dotted parabola, broken where the t-rex is.
    reach, height = 34, 34
    path = set()
    for x in range(-reach, reach + 1):
        if abs(x) % 4 == 2:
            path.add((middle + x, -2 - round(height * (1 - (x / reach) ** 2))))
    path = {(x, y) for x, y in path if not middle - 14 <= x <= middle + 14}

    ground = block(range(COLUMNS), (0,))
    return [pixels(ground, COMMENT), pixels(path, PINK), pixels(diamond, GREEN),
            pixels(letters, FOREGROUND), pixels(rex, PURPLE)]


def banner():
    leading = 0.95
    # Two lines of title fill the height from TOP to BASELINE.
    size = (BASELINE - TOP) / (leading + CAP)

    art = [
        set_type(BOLD, TITLE[0], MARGIN - 2, BASELINE - leading * size, size, FOREGROUND, -0.02),
        # The stem of the M starts inside its box; pull it out to the margin.
        set_type(BOLD, TITLE[1], MARGIN - 9, BASELINE, size, FOREGROUND, -0.02),
        set_type(MEDIUM, TAGLINE, MARGIN - 2, CAPTION, 22, FOREGROUND),
        *picture(),
    ]

    body = "\n".join(art)
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}" role="img" aria-labelledby="title desc">
<title id="title">{" ".join(TITLE)}</title>
<desc id="desc">{TAGLINE}. A pixel-art t-rex jumps over the Vim logo.</desc>
<rect width="{W}" height="{H}" fill="{BACKGROUND}"/>
{body}
</svg>
"""


BOLD = {
    # character: (advance width, outline)
    "glyphs": {
        "M": (1831, "M111 0V1490H560L806 796Q827 730 858 624Q890 519 917 423Q944 519 976 624Q1007 730 1027 796L1270 1490H1719V0H1418V708Q1418 786 1422 908Q1425 1030 1428 1153Q1389 1023 1353 902Q1317 780 1293 708L1041 0H791L536 708Q513 777 478 892Q442 1007 404 1132Q407 1014 410 898Q413 783 413 708V0Z"),
        "V": (1445, "M532 0 9 1490H344L585 765Q619 658 655 538Q691 417 731 280Q770 417 804 538Q839 658 872 765L1105 1490H1436L924 0Z"),
        "e": (1150, "M586 -24Q426 -24 308 47Q189 118 124 242Q58 367 58 527Q58 688 124 813Q191 938 308 1009Q425 1080 576 1080Q732 1080 848 1010Q965 941 1030 818Q1096 694 1096 533V454H345Q349 337 414 267Q479 197 595 197Q681 197 738 234Q796 271 816 332H1085Q1066 227 996 147Q926 67 820 22Q714 -24 586 -24ZM347 642H818Q807 741 744 798Q682 856 582 856Q483 856 421 798Q359 741 347 642Z"),
        "i": (503, "M104 0V1056H399V0ZM251 1189Q178 1189 130 1234Q82 1278 82 1346Q82 1414 130 1458Q178 1503 251 1503Q323 1503 371 1458Q419 1414 419 1346Q419 1278 371 1234Q323 1189 251 1189Z"),
        "n": (1199, "M399 587V0H104V1056H394V890Q448 980 529 1029Q610 1078 724 1078Q892 1078 993 970Q1094 861 1094 661V0H800V607Q800 713 749 768Q698 824 606 824Q515 824 457 767Q399 710 399 587Z"),
        "o": (1189, "M594 -24Q434 -24 314 45Q193 114 126 238Q58 361 58 527Q58 693 126 817Q193 941 314 1010Q434 1080 594 1080Q755 1080 876 1010Q996 941 1064 817Q1131 693 1131 527Q1131 362 1064 238Q996 114 876 45Q755 -24 594 -24ZM594 215Q702 215 768 298Q834 380 834 527Q834 675 768 758Q702 841 594 841Q487 841 421 758Q355 675 355 527Q355 380 421 298Q487 215 594 215Z"),
        "s": (1065, "M543 -26Q337 -26 202 68Q68 162 54 332H344Q352 263 402 224Q452 185 538 185Q620 185 667 216Q714 247 714 296Q714 338 678 364Q641 389 577 402L392 438Q78 498 78 746Q78 896 199 987Q320 1078 526 1078Q731 1078 856 982Q981 886 985 721H712Q711 784 662 826Q612 869 534 869Q458 869 415 836Q372 804 372 757Q372 716 406 690Q439 664 500 651L700 612Q860 581 936 510Q1011 440 1011 323Q1011 218 952 140Q892 61 786 18Q681 -26 543 -26Z"),
        "t": (755, "M711 1056V825H495V326Q495 272 516 252Q538 231 598 231H711V0H539Q365 0 282 68Q200 136 200 280V825H18V1056H200V1344H495V1056Z"),
        "x": (1100, "M12 0 390 538 38 1056H360L453 908Q480 862 505 819Q530 776 555 733Q580 776 606 819Q631 862 659 908L754 1056H1071L715 545L1088 0H765L659 162Q630 210 604 254Q578 299 552 343Q525 299 498 254Q471 210 442 162L334 0Z"),
    },
    "kerning": {
        "Ve": -162,
        "ex": -55,
    },
}

MEDIUM = {
    # character: (advance width, outline)
    "glyphs": {
        " ": (546, ""),
        "L": (1158, "M165 0V1490H393V196H1068V0Z"),
        "R": (1327, "M165 0V1490H699Q871 1490 986 1430Q1101 1370 1158 1264Q1215 1159 1215 1022Q1215 872 1147 762Q1079 653 943 602L1271 0H1012L710 563Q704 563 697 563H393V0ZM393 758H675Q839 758 912 828Q984 897 984 1022Q984 1148 911 1222Q838 1295 673 1295H393Z"),
        "V": (1452, "M590 0 51 1490H297L587 661Q615 576 651 458Q687 339 731 183Q775 342 810 459Q845 576 872 661L1154 1490H1401L869 0Z"),
        "a": (1163, "M461 -25Q354 -25 268 14Q183 54 133 130Q83 206 83 316Q83 411 120 472Q157 534 219 570Q281 605 358 623Q434 641 513 650Q661 667 728 680Q795 692 795 751V757Q795 850 740 902Q686 953 581 953Q471 953 408 905Q345 857 322 800L115 854Q153 954 224 1015Q295 1076 386 1104Q478 1132 578 1132Q645 1132 721 1116Q797 1100 864 1058Q931 1017 973 940Q1015 863 1015 742V0H802V153H791Q758 87 678 31Q597 -25 461 -25ZM510 152Q599 152 663 188Q727 223 762 280Q796 337 796 403V546Q780 530 728 518Q675 507 617 499Q559 491 525 487Q432 474 366 436Q299 399 299 313Q299 233 358 192Q418 152 510 152Z"),
        "e": (1203, "M630 -23Q465 -23 345 48Q225 119 160 248Q96 377 96 551Q96 723 160 854Q223 985 339 1058Q455 1132 611 1132Q738 1132 852 1076Q967 1019 1038 896Q1110 772 1110 570V492H317Q323 330 409 244Q495 159 632 159Q724 159 790 199Q857 239 886 317L1093 268Q1053 137 931 57Q809 -23 630 -23ZM318 656H892Q880 788 810 869Q739 950 612 950Q480 950 404 864Q327 777 318 656Z"),
        "i": (516, "M148 0V1118H368V0ZM259 1289Q202 1289 162 1327Q121 1365 121 1419Q121 1474 162 1512Q202 1550 259 1550Q316 1550 357 1512Q398 1474 398 1419Q398 1365 357 1327Q316 1289 259 1289Z"),
        "l": (516, "M368 1490V0H148V1490Z"),
        "m": (1819, "M148 0V1118H357L362 909Q405 1025 491 1081Q577 1137 677 1137Q786 1137 858 1075Q930 1013 963 902Q1005 1015 1102 1076Q1198 1137 1317 1137Q1416 1137 1496 1094Q1576 1051 1624 966Q1671 881 1671 754V0H1451V732Q1451 844 1388 894Q1326 944 1241 944Q1137 944 1078 880Q1018 816 1018 716V0H801V746Q801 836 744 890Q686 944 597 944Q505 944 436 880Q368 817 368 695V0Z"),
        "n": (1232, "M368 662V0H148V1118H358L359 903Q411 1021 498 1076Q586 1132 704 1132Q875 1132 980 1024Q1084 917 1084 710V0H864V683Q864 804 801 872Q738 940 628 940Q516 940 442 868Q368 795 368 662Z"),
        "o": (1237, "M618 -23Q461 -23 344 49Q226 121 161 250Q96 380 96 553Q96 727 161 858Q226 988 344 1060Q461 1132 618 1132Q776 1132 894 1060Q1011 988 1076 858Q1141 727 1141 553Q1141 380 1076 250Q1011 121 894 49Q776 -23 618 -23ZM618 163Q720 163 786 216Q853 270 886 358Q918 447 918 553Q918 660 886 750Q853 839 786 892Q720 946 618 946Q517 946 451 892Q385 839 352 750Q320 660 320 553Q320 447 352 358Q385 270 451 216Q517 163 618 163Z"),
        "r": (792, "M148 0V1118H361V938H373Q403 1029 480 1082Q558 1134 656 1134Q677 1134 704 1132Q732 1130 749 1128V918Q737 921 703 926Q669 930 634 930Q519 930 444 860Q368 789 368 679V0Z"),
        "s": (1103, "M549 -23Q367 -23 248 56Q128 134 98 283L305 326Q350 155 551 155Q658 155 720 200Q783 244 783 306Q783 412 626 447L438 490Q130 559 130 799Q130 899 186 974Q241 1049 338 1090Q436 1132 563 1132Q744 1132 847 1054Q950 977 986 853L789 810Q768 869 716 914Q664 958 565 958Q474 958 413 917Q352 876 352 813Q352 757 392 722Q433 688 525 667L705 627Q1010 558 1010 325Q1010 223 952 144Q893 66 789 22Q685 -23 549 -23Z"),
        "t": (697, "M626 1118V939H403V302Q403 235 432 204Q460 172 525 172Q543 172 570 176Q598 180 618 184L657 8Q622 -4 582 -10Q541 -15 503 -15Q351 -15 267 64Q183 142 183 284V939H20V1118H183V1384H403V1118Z"),
        "x": (1141, "M57 0 439 574 80 1118H328L454 915Q490 856 519 802Q548 747 575 696Q602 747 630 802Q657 856 694 915L823 1118H1067L703 566L1084 0H837L687 238Q652 294 624 346Q595 398 568 448Q543 398 516 346Q489 294 454 238L302 0Z"),
    },
    "kerning": {
        "Re": -28,
        "ea": 20,
        "ex": -44,
        "rm": 26,
        "rn": 26,
        "te": -20,
    },
}

if __name__ == "__main__":
    OUT.write_text(banner(), encoding="utf-8")
    print(f"wrote {OUT}")
