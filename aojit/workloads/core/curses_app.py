"""Small full-screen curses app driven by pty_drive.py: windows, colors, panels, pads, keys."""
import curses, curses.panel, sys


def main(scr):
    curses.start_color(); curses.use_default_colors()
    for i in range(1, 8):
        curses.init_pair(i, i, -1)
    curses.curs_set(0); scr.keypad(True)
    h, w = scr.getmaxyx()
    win = curses.newwin(h - 4, w // 2, 1, 0); win.box()
    side = curses.newwin(h - 4, w - w // 2, 1, w // 2); side.box()
    pan = curses.panel.new_panel(curses.newwin(8, 30, 5, 10)); pan.window().box(); pan.hide()
    pad = curses.newpad(500, 200)
    for i in range(500):
        pad.addstr(i, 0, f'{i:04d} ' + 'pad line ' * 10, curses.color_pair(i % 7 + 1))
    y = x = top = 0
    scr.addstr(0, 0, 'READY', curses.A_BOLD); scr.refresh()
    while True:
        k = scr.getch()
        if k == ord('q'):
            break
        y += {ord('j'): 1, ord('k'): -1, curses.KEY_DOWN: 1, curses.KEY_UP: -1}.get(k, 0)
        x += {ord('l'): 1, ord('h'): -1}.get(k, 0)
        top += {curses.KEY_NPAGE: 20, curses.KEY_PPAGE: -20, ord('+'): 5, ord('-'): -5}.get(k, 0)
        y, x, top = max(0, min(y, h - 7)), max(0, min(x, w // 2 - 4)), max(0, min(top, 450))
        if k == ord('\t'):
            pan.show() if pan.hidden() else pan.hide()
        win.erase(); win.box()
        for i in range(h - 6):
            win.addnstr(i + 1, 1, f'row {i} key {k}', w // 2 - 2, curses.A_REVERSE if i == y else curses.color_pair(i % 7 + 1))
        win.addch(y + 1, x + 1, ord('@'), curses.A_BOLD)
        side.erase(); side.box(); side.addstr(1, 1, f'top={top} y={y} x={x}', curses.A_UNDERLINE)
        win.noutrefresh(); side.noutrefresh()
        pad.noutrefresh(top, 0, h - 3, 0, h - 1, w - 1)
        curses.panel.update_panels(); curses.doupdate()


curses.wrapper(main)
print('CURSES-DONE', flush=True)
