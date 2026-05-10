import curses
import time
import random
import math
import threading

# ─── Color pair IDs ───────────────────────────────────────────────────────────
CP_GREEN_BLACK  = 1
CP_RED_BLACK    = 2
CP_YELLOW_BLACK = 3
CP_CYAN_BLACK   = 4
CP_WHITE_BLACK  = 5
CP_BLACK_GREEN  = 6
CP_BLACK_RED    = 7
CP_MAGENTA_BLACK= 8
CP_DIM_BLACK    = 9

# ─── Card generation ──────────────────────────────────────────────────────────
CARD_PREFIXES = {
    'VISA':       ['4'],
    'MASTERCARD': ['51','52','53','54','55'],
    'AMEX':       ['34','37'],
    'DISCOVER':   ['6011','644','645','646','647','648','649','65'],
}

def luhn_checksum(number):
    digits = [int(d) for d in str(number)]
    odd_digits = digits[-1::-2]
    even_digits = digits[-2::-2]
    total = sum(odd_digits)
    for d in even_digits:
        total += sum(divmod(d * 2, 10))
    return total % 10

def generate_card():
    brand = random.choice(list(CARD_PREFIXES.keys()))
    prefix = random.choice(CARD_PREFIXES[brand])
    length = 15 if brand == 'AMEX' else 16
    number = prefix
    while len(number) < length - 1:
        number += str(random.randint(0, 9))
    # complete with luhn
    for check in range(10):
        candidate = number + str(check)
        if luhn_checksum(candidate) == 0:
            number = candidate
            break
    month = random.randint(1, 12)
    year  = random.randint(26, 30)
    cvv   = ''.join([str(random.randint(0,9)) for _ in range(4 if brand=='AMEX' else 3)])
    status = random.choices(['LIVE', 'DEAD', 'CHECKING'], weights=[30, 50, 20])[0]
    return {
        'brand':  brand,
        'number': number,
        'exp':    f"{month:02d}/{year:02d}",
        'cvv':    cvv,
        'status': status,
    }

# ─── Server cube drawing ───────────────────────────────────────────────────────
CUBE_TEMPLATE = [
    "  ╔═══════╗  ",
    " ╱│       │╲ ",
    "╔═╪═══════╪═╗",
    "║ │  SRV  │ ║",
    "║ │ {id:<5} │ ║",
    "╚═╪═══════╪═╝",
    " ╲│       │╱ ",
    "  ╚═══════╝  ",
]
CUBE_W = 14
CUBE_H = 8

def draw_cube(win, y, x, server_id, online):
    color = curses.color_pair(CP_GREEN_BLACK) | curses.A_BOLD if online else curses.color_pair(CP_RED_BLACK) | curses.A_BOLD
    led   = "● ONLINE " if online else "● OFFLINE"
    led_color = curses.color_pair(CP_GREEN_BLACK) | curses.A_BOLD if online else curses.color_pair(CP_RED_BLACK) | curses.A_BOLD
    for i, line in enumerate(CUBE_TEMPLATE):
        row = line.replace('{id:<5}', f'#{server_id:<4}')
        try:
            win.addstr(y + i, x, row, color)
        except curses.error:
            pass
    try:
        win.addstr(y + CUBE_H, x + 2, led, led_color)
    except curses.error:
        pass

# ─── Main ─────────────────────────────────────────────────────────────────────
def main(stdscr):
    curses.curs_set(0)
    stdscr.nodelay(True)
    curses.start_color()
    curses.use_default_colors()

    curses.init_pair(CP_GREEN_BLACK,   curses.COLOR_GREEN,   curses.COLOR_BLACK)
    curses.init_pair(CP_RED_BLACK,     curses.COLOR_RED,     curses.COLOR_BLACK)
    curses.init_pair(CP_YELLOW_BLACK,  curses.COLOR_YELLOW,  curses.COLOR_BLACK)
    curses.init_pair(CP_CYAN_BLACK,    curses.COLOR_CYAN,    curses.COLOR_BLACK)
    curses.init_pair(CP_WHITE_BLACK,   curses.COLOR_WHITE,   curses.COLOR_BLACK)
    curses.init_pair(CP_BLACK_GREEN,   curses.COLOR_BLACK,   curses.COLOR_GREEN)
    curses.init_pair(CP_BLACK_RED,     curses.COLOR_BLACK,   curses.COLOR_RED)
    curses.init_pair(CP_MAGENTA_BLACK, curses.COLOR_MAGENTA, curses.COLOR_BLACK)
    curses.init_pair(CP_DIM_BLACK,     8 if curses.COLORS > 8 else curses.COLOR_WHITE, curses.COLOR_BLACK)

    # State
    server_states  = [random.choice([True, False]) for _ in range(6)]
    server_timers  = [0.0] * 6
    cards          = []
    live_count     = 0
    dead_count     = 0
    checked_count  = 0
    start_time     = time.time()
    tick           = 0
    card_add_timer = 0.0

    while True:
        height, width = stdscr.getmaxyx()
        stdscr.erase()

        now = time.time()
        elapsed = now - start_time

        # Section widths
        left_w  = 24
        right_w = 18
        mid_w   = max(10, width - left_w - right_w)

        # ── BORDERS ─────────────────────────────────────────────────────
        border_col = curses.color_pair(CP_CYAN_BLACK)

        # Draw vertical dividers
        for row in range(height):
            try: stdscr.addch(row, left_w - 1,      '│', border_col)
            except curses.error: pass
            try: stdscr.addch(row, left_w + mid_w,   '│', border_col)
            except curses.error: pass

        # ── LEFT PANEL: Tools & Info ─────────────────────────────────────
        lp = curses.color_pair(CP_CYAN_BLACK) | curses.A_BOLD
        title = "┌─ TOOLS & INFO ─┐"
        try: stdscr.addstr(0, 0, title[:left_w-1], lp)
        except curses.error: pass

        uptime_str = f"{int(elapsed//3600):02d}:{int((elapsed%3600)//60):02d}:{int(elapsed%60):02d}"
        tools = [
            ("", ""),
            (" CARD CHECKER v2.0", CP_YELLOW_BLACK),
            (" ─────────────────", CP_DIM_BLACK),
            (f" UPTIME  {uptime_str}", CP_GREEN_BLACK),
            (f" CHECKED {checked_count:>6}", CP_WHITE_BLACK),
            (f" LIVE    {live_count:>6}", CP_GREEN_BLACK),
            (f" DEAD    {dead_count:>6}", CP_RED_BLACK),
            (" ─────────────────", CP_DIM_BLACK),
            (" [F1]  PAUSE/RUN  ", CP_CYAN_BLACK),
            (" [F2]  CLEAR LIST ", CP_CYAN_BLACK),
            (" [F5]  REFRESH    ", CP_CYAN_BLACK),
            (" [Q]   QUIT       ", CP_RED_BLACK),
            (" ─────────────────", CP_DIM_BLACK),
            (" LUHN  : ENABLED  ", CP_GREEN_BLACK),
            (" PROXY : ROTATING ", CP_YELLOW_BLACK),
            (" GATE  : STRIPE   ", CP_MAGENTA_BLACK),
            (" THRD  : 16       ", CP_WHITE_BLACK),
            (" ─────────────────", CP_DIM_BLACK),
            (" STATUS LEGEND:   ", CP_WHITE_BLACK),
            (" ● LIVE           ", CP_GREEN_BLACK),
            (" ● DEAD           ", CP_RED_BLACK),
            (" ● CHECKING       ", CP_YELLOW_BLACK),
            (" ─────────────────", CP_DIM_BLACK),
        ]
        for i, (text, cp) in enumerate(tools):
            row = i + 1
            if row >= height - 1: break
            try:
                clr = curses.color_pair(cp) if cp else 0
                stdscr.addstr(row, 0, text[:left_w-2].ljust(left_w-2), clr)
            except curses.error:
                pass

        # ── MIDDLE PANEL: Card list ──────────────────────────────────────
        mid_x = left_w
        header_color = curses.color_pair(CP_CYAN_BLACK) | curses.A_BOLD

        hdr = f" {'CARD NUMBER':<19} {'EXP':<7} {'CVV':<4} {'TYPE':<11} {'STATUS'}"
        try: stdscr.addstr(0, mid_x, hdr[:mid_w], header_color)
        except curses.error: pass
        try: stdscr.addstr(1, mid_x, "─" * (mid_w - 1), curses.color_pair(CP_DIM_BLACK))
        except curses.error: pass

        visible_rows = height - 3
        display_cards = cards[-(visible_rows):] if len(cards) > visible_rows else cards
        for i, card in enumerate(display_cards):
            row = i + 2
            if row >= height - 1: break
            st = card['status']
            if st == 'LIVE':
                sc = curses.color_pair(CP_GREEN_BLACK) | curses.A_BOLD
                dot = '●'
            elif st == 'DEAD':
                sc = curses.color_pair(CP_RED_BLACK)
                dot = '●'
            else:
                sc = curses.color_pair(CP_YELLOW_BLACK) | curses.A_BOLD
                dot = '◌'

            num = card['number']
            # Format with spaces every 4 digits
            fmt_num = ' '.join([num[j:j+4] for j in range(0, len(num), 4)])
            line = f" {fmt_num:<19} {card['exp']:<7} {card['cvv']:<4} {card['brand']:<11} {dot} {st}"
            try:
                stdscr.addstr(row, mid_x, line[:mid_w], sc)
            except curses.error:
                pass

        # ── RIGHT PANEL: Server cubes ────────────────────────────────────
        rp_x = left_w + mid_w + 1
        rp_title = "┌─ SERVERS ─┐"
        try: stdscr.addstr(0, rp_x, rp_title[:right_w-1], curses.color_pair(CP_CYAN_BLACK) | curses.A_BOLD)
        except curses.error: pass

        # 6 servers arranged 2 columns x 3 rows
        cube_spacing_y = CUBE_H + 3
        cube_spacing_x = CUBE_W + 1
        for idx in range(6):
            col = idx % 2
            row_idx = idx // 2
            cy = 1 + row_idx * cube_spacing_y
            cx = rp_x + col * (CUBE_W + 1)
            if cy + CUBE_H + 1 < height and cx + CUBE_W < width:
                draw_cube(stdscr, cy, cx, idx + 1, server_states[idx])

        # ── BOTTOM STATUS BAR ────────────────────────────────────────────
        bar_text = f" CARD CHECKER TERMINAL | {time.strftime('%Y-%m-%d %H:%M:%S')} | LIVE:{live_count}  DEAD:{dead_count}  CHECKED:{checked_count} "
        try:
            stdscr.addstr(height - 1, 0, bar_text[:width-1].ljust(width-1),
                          curses.color_pair(CP_BLACK_GREEN) | curses.A_BOLD)
        except curses.error:
            pass

        stdscr.refresh()

        # ── UPDATE STATE ─────────────────────────────────────────────────
        tick += 1
        time.sleep(0.05)

        # Toggle server states randomly
        for i in range(6):
            server_timers[i] += 0.05
            if server_timers[i] > random.uniform(2, 6):
                server_states[i] = random.choices([True, False], weights=[80, 20])[0]
                server_timers[i] = 0.0

        # Add a new card periodically
        card_add_timer += 0.05
        if card_add_timer >= 0.3:
            card_add_timer = 0.0
            c = generate_card()
            cards.append(c)
            checked_count += 1
            if c['status'] == 'LIVE':
                live_count += 1
            elif c['status'] == 'DEAD':
                dead_count += 1
            if len(cards) > 2000:
                cards = cards[-1000:]

        # Key handling
        try:
            key = stdscr.getch()
        except:
            key = -1

        if key in (ord('q'), ord('Q')):
            break
        elif key == curses.KEY_F2:
            cards.clear()
            live_count = dead_count = checked_count = 0
        elif key == curses.KEY_F5:
            server_states = [random.choice([True, False]) for _ in range(6)]

curses.wrapper(main)
