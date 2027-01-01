/* hyprminix-saver FILE - the screensaver: the text in FILE in several ways
 * on the whole terminal, until a key, the mouse or a loss of the focus ends
 * it.  The colors are the terminal's, so those of the theme. */
#include <sys/ioctl.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <termios.h>
#include <time.h>
#include <unistd.h>

#define MAXCELLS 2000
#define FRAME 66		/* ms: 15 pictures a second */

struct cell { int x, y, ch, x0, y0, t0; } cell[MAXCELLS];
struct shown { short ch, color; };
static int ncells, rows, cols, lw, lh;
static struct shown *now, *next;
static struct termios old;
static volatile sig_atomic_t done, resized;
static const int palette[] = { 36, 96, 34, 94, 35, 95 };
#define NPAL ((int)(sizeof(palette) / sizeof(palette[0])))

static void on_signal(int s) { if (s == SIGWINCH) resized = 1; else done = 1; }

static void finish(void)
{
	printf("\033[?1003l\033[?1006l\033[?1004l\033[0m\033[?25h\033[?1049l");
	fflush(stdout);
	tcsetattr(0, TCSANOW, &old);
}

static void load(const char *file)
{
	FILE *f = fopen(file, "r");
	int c, x = 0, y = 0;

	if (f == NULL) { perror(file); exit(1); }
	while ((c = getc(f)) != EOF && ncells < MAXCELLS) {
		if (c == '\n') { x = 0; y++; continue; }
		if (c > ' ') {
			cell[ncells].x = x; cell[ncells].y = y;
			cell[ncells++].ch = c;
			if (x >= lw) lw = x + 1;
			lh = y + 1;
		}
		x++;
	}
	fclose(f);
}

static void size(void)
{
	struct winsize w;

	rows = 24; cols = 80;
	if (ioctl(1, TIOCGWINSZ, &w) == 0 && w.ws_row > 0 && w.ws_col > 0) {
		rows = w.ws_row; cols = w.ws_col;
	}
	free(now); free(next);
	now = calloc(rows * cols, sizeof(*now));
	next = calloc(rows * cols, sizeof(*next));
	if (now == NULL || next == NULL) exit(1);
	printf("\033[0m\033[2J");
	resized = 0;
}

static void put(int x, int y, int ch, int color)
{
	if (x < 0 || y < 0 || x >= cols || y >= rows) return;
	next[y * cols + x].ch = ch; next[y * cols + x].color = color;
}

/* Write what changed, then wait; 0 when somebody is there. */
static int show(void)
{
	static long since;
	struct pollfd p = { 0, POLLIN, 0 };
	char b[256];
	int x, y, n, color = -1, at = -1;

	for (y = 0; y < rows; y++) for (x = 0; x < cols; x++) {
		struct shown *s = &next[y * cols + x];
		if (s->ch == now[y * cols + x].ch &&
		    (s->color == now[y * cols + x].color || s->ch == 0))
			continue;
		if (at != y * cols + x) printf("\033[%d;%dH", y + 1, x + 1);
		if (s->ch != 0 && s->color != color)
			printf("\033[%dm", color = s->color);
		putchar(s->ch ? s->ch : ' ');
		at = x + 1 < cols ? y * cols + x + 1 : -1;
	}
	memcpy(now, next, rows * cols * sizeof(*now));
	memset(next, 0, rows * cols * sizeof(*next));
	if (fflush(stdout) != 0) return 0;
	since++;
	n = poll(&p, 1, FRAME);
	if (done) return 0;
	if (n > 0) {
		if ((n = read(0, b, sizeof(b))) <= 0) return 0;
		/* Not the answer to our own start, or "focus gained". */
		if (since > 8 && !(n == 3 && memcmp(b, "\033[I", 3) == 0))
			return 0;
		if (n == 3 && memcmp(b, "\033[O", 3) == 0) return 0;
	}
	if (resized) { size(); }
	return 1;
}

static int shade(const struct cell *c, int t)
{
	int i = (c->x + 2 * c->y + NPAL * 40 - t / 2 % (NPAL * 8)) / 8;
	return palette[i % NPAL];
}
static int noise(void) { return '!' + rand() % ('~' - '!'); }

/* The text comes (dir 1) or goes (dir -1) in one of four ways. */
static int move(int how, int dir, int ox, int oy, int *t)
{
	enum { STEPS = 30, SPREAD = 30 };
	int i, k, s;

	for (i = 0; i < ncells; i++) {
		struct cell *c = &cell[i];
		switch (how) {
		case 0:		/* from everywhere */
			c->x0 = rand() % cols - ox; c->y0 = rand() % rows - oy;
			c->t0 = rand() % SPREAD; break;
		case 1:		/* it rains */
			c->x0 = c->x; c->y0 = -oy - 1;
			c->t0 = rand() % SPREAD; break;
		case 2:		/* decoded, from the left */
			c->x0 = c->x; c->y0 = c->y;
			c->t0 = c->x * SPREAD / lw; break;
		default:	/* line by line from both sides */
			c->x0 = c->y % 2 ? cols - ox : -ox - 1;
			c->y0 = c->y; c->t0 = c->y * SPREAD / lh; break;
		}
	}
	for (k = 0; k <= STEPS + SPREAD; k++, ++*t) {
		for (i = 0; i < ncells; i++) {
			struct cell *c = &cell[i];
			s = (dir > 0 ? k : STEPS + SPREAD - k) - c->t0;
			if (s < 0) continue;
			if (s >= STEPS) {
				put(ox + c->x, oy + c->y, c->ch, shade(c, *t));
				continue;
			}
			if (how == 2) {
				put(ox + c->x, oy + c->y, noise(), 32);
				continue;
			}
			/* Fast at first, then slower: 1 - (1 - s)^2. */
			s = STEPS * STEPS - (STEPS - s) * (STEPS - s);
			put(ox + c->x0 + (c->x - c->x0) * s / (STEPS * STEPS),
			    oy + c->y0 + (c->y - c->y0) * s / (STEPS * STEPS),
			    c->ch, shade(c, *t));
		}
		if (!show()) return 0;
	}
	return 1;
}

int main(int argc, char **argv)
{
	struct sigaction sa;
	struct termios raw;
	int i, k, t = 0, how = 0, ox, oy;

	if (argc != 2 || !isatty(0) || !isatty(1)) {
		fprintf(stderr, "usage: hyprminix-saver FILE (in a terminal)\n");
		return 1;
	}
	load(argv[1]);
	srand((unsigned)(time(NULL) ^ getpid()));
	memset(&sa, 0, sizeof(sa));
	sa.sa_handler = on_signal;
	sigaction(SIGWINCH, &sa, NULL); sigaction(SIGTERM, &sa, NULL);
	sigaction(SIGINT, &sa, NULL); sigaction(SIGHUP, &sa, NULL);
	tcgetattr(0, &old);
	raw = old; raw.c_lflag &= ~(ICANON | ECHO | ISIG);
	raw.c_cc[VMIN] = 1; raw.c_cc[VTIME] = 0;
	tcsetattr(0, TCSANOW, &raw);
	atexit(finish);
	printf("\033[?1049h\033[?25l\033[?1004h\033[?1006h\033[?1003h");
	size();
	for (how = rand() % 4;; how = (how + 1 + rand() % 3) % 4) {
		ox = cols > lw ? rand() % (cols - lw + 1) : 0;
		oy = rows > lh ? rand() % (rows - lh + 1) : 0;
		if (!move(how, 1, ox, oy, &t)) return 0;
		for (k = 0; k < 120; k++, t++) {
			for (i = 0; i < ncells; i++)
				put(ox + cell[i].x, oy + cell[i].y,
				    cell[i].ch, shade(&cell[i], t));
			if (!show()) return 0;
		}
		if (!move(rand() % 4, -1, ox, oy, &t)) return 0;
		for (k = 0; k < 15; k++) if (!show()) return 0;
	}
}
