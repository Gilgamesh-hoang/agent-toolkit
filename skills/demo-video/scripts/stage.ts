import { chromium, type Browser, type BrowserContext, type Locator, type Page } from '@playwright/test';
import { mkdirSync, renameSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

export type StorageState = Awaited<ReturnType<BrowserContext['storageState']>>;

export interface DemoConfig {
    /** Origin the scenes open, e.g. `http://localhost:4444`. */
    baseUrl: string;
    /** Where finished videos land. Default: `<workdir>/out` (the folder above support/), whatever the cwd is. */
    outDir?: string;
    /**
     * Sign `who` in and return the Playwright storage state, or undefined for public pages.
     * Called once per scene, on purpose: access tokens live minutes and refresh tokens are often single-use,
     * so a cached state goes stale between recordings.
     */
    login?: (browser: Browser, who: string, baseUrl: string) => Promise<StorageState | undefined>;
    /** CSS that hides UI noise that must not be on tape (cookie / notification banners, chat widgets). */
    hideCss?: string;
    cursorColor?: string;
    /** Color of the `highlight()` ring. Default red (same as `cursorColor`); a hollow ring held for ~1.5s reads
     * differently from the solid cursor dot and its brief click ripple, so sharing the color is fine. */
    highlightColor?: string;
    /** Browser locale, e.g. `en-US`. The captions are independent of it. */
    locale?: string;
}

export const DESKTOP = { width: 1280, height: 720 };
export const PHONE = { width: 390, height: 844 };

let cfg: DemoConfig = { baseUrl: 'http://localhost:3000' };
export const configure = (c: DemoConfig) => void (cfg = { ...cfg, ...c });
export const outDir = () => cfg.outDir ?? join(dirname(fileURLToPath(import.meta.url)), '..', 'out');
const rawDir = () => join(outDir(), '.raw');

const endTimes = new Map<string, number>();
/** Return the wall-clock ms at which a recording finished in this run ended; side-by-side composing aligns on it. */
export function endedAt(video: string): number {
    const at = endTimes.get(video);
    if (at === undefined) throw new Error(`No end time for ${video}: compose only recordings finished by scene() in this run`);
    return at;
}

// Playwright only gets video frames when the page repaints, so force one to pin where a recording begins and ends.
const paint = (page: Page) =>
    page.evaluate(
        () =>
            new Promise<void>((done) => {
                const dot = document.createElement('i');
                dot.style.cssText = 'position:fixed;left:0;top:0;width:2px;height:2px;z-index:2147483647;background:#888';
                document.documentElement.append(dot);
                requestAnimationFrame(() => requestAnimationFrame(() => (dot.remove(), done())));
            }),
    );

const overlay = () => {
    const cursorColor = cfg.cursorColor ?? '#e53935';
    const highlightColor = cfg.highlightColor ?? '#e53935';
    return `
  const cursor = document.createElement('div');
  cursor.style.cssText = 'position:fixed;z-index:2147483647;width:20px;height:20px;border-radius:50%;background:${cursorColor};border:2px solid #fff;box-shadow:0 0 0 1px #0004;pointer-events:none;transform:translate(-50%,-50%);left:-50px;top:-50px';
  const ripple = document.createElement('div');
  ripple.style.cssText = 'position:fixed;z-index:2147483647;width:36px;height:36px;margin:-18px 0 0 -18px;border-radius:50%;border:3px solid ${cursorColor};pointer-events:none;opacity:0;left:-999px;top:-999px';
  const rippleStyle = document.createElement('style');
  rippleStyle.textContent = '@keyframes __demoRipple{0%{transform:scale(.3);opacity:.9}100%{transform:scale(2.2);opacity:0}}';
  const caption = document.createElement('div');
  caption.style.cssText = 'position:fixed;z-index:2147483647;left:50%;bottom:24px;transform:translateX(-50%);max-width:92vw;text-align:center;background:#000d;color:#fff;padding:10px 18px;border-radius:10px;font:600 17px/1.35 system-ui;opacity:0;transition:opacity .25s;pointer-events:none';
  if (innerWidth < 500) { caption.style.bottom = 'auto'; caption.style.top = '14px'; caption.style.font = '600 14px/1.3 system-ui'; caption.style.padding = '7px 12px'; }
  const hl = document.createElement('div');
  hl.style.cssText = 'position:fixed;z-index:2147483646;border-radius:10px;pointer-events:none;opacity:0;transition:opacity .2s;animation:__demoPulse 1.2s ease-in-out infinite';
  const hlStyle = document.createElement('style');
  hlStyle.textContent = '@keyframes __demoPulse{0%,100%{box-shadow:0 0 0 3px #fff,0 0 0 6px ${highlightColor},0 0 16px 4px ${highlightColor}}50%{box-shadow:0 0 0 3px #fff,0 0 0 9px ${highlightColor},0 0 28px 10px ${highlightColor}}}';
  const hide = document.createElement('style');
  hide.textContent = ${JSON.stringify(cfg.hideCss ?? '')};
  const mount = () => document.body && document.body.append(cursor, ripple, rippleStyle, caption, hl, hlStyle, hide);
  document.readyState === 'loading' ? document.addEventListener('DOMContentLoaded', mount) : mount();
  addEventListener('mousemove', e => { cursor.style.left = e.clientX + 'px'; cursor.style.top = e.clientY + 'px'; }, true);
  addEventListener('mousedown', e => {
    cursor.style.transform = 'translate(-50%,-50%) scale(.7)';
    ripple.style.animation = 'none';
    ripple.style.left = e.clientX + 'px';
    ripple.style.top = e.clientY + 'px';
    ripple.style.opacity = '1';
    void ripple.offsetWidth;
    ripple.style.animation = '__demoRipple .5s ease-out forwards';
  }, true);
  addEventListener('mouseup', () => { cursor.style.transform = 'translate(-50%,-50%) scale(1)'; }, true);
  window.__say = t => { caption.textContent = t; caption.style.opacity = t ? 1 : 0; };
  window.__highlight = (x, y, w, h) => { hl.style.left = x + 'px'; hl.style.top = y + 'px'; hl.style.width = w + 'px'; hl.style.height = h + 'px'; hl.style.opacity = '1'; };
  window.__clearHighlight = () => { hl.style.opacity = '0'; };
`;
};

export async function launch(): Promise<Browser> {
    mkdirSync(rawDir(), { recursive: true });
    return chromium.launch();
}

/**
 * Ready-made `login` for a plain username/password form. For SSO with extra screens (tenant picker,
 * consent) pass `after` and drive them there; see references/gotchas.md.
 */
export function formLogin(o: {
    path: string;
    credentials: (who: string) => { username: string; password: string };
    userSelector?: string;
    passSelector?: string;
    submitSelector?: string;
    /** Runs after submit; return when the app is signed in. Default: wait for the URL to leave the login page. */
    after?: (page: Page, baseUrl: string) => Promise<void>;
}): NonNullable<DemoConfig['login']> {
    return async (browser, who, baseUrl) => {
        const { username, password } = o.credentials(who);
        const context = await browser.newContext({ viewport: DESKTOP });
        const page = await context.newPage();
        await page.goto(`${baseUrl}${o.path}`, { waitUntil: 'commit' });
        await page.waitForSelector(o.userSelector ?? 'input[name=username], input[type=email]', { timeout: 30_000 });
        await page.fill(o.userSelector ?? 'input[name=username], input[type=email]', username);
        await page.fill(o.passSelector ?? 'input[type=password]', password);
        await page.click(o.submitSelector ?? 'button[type=submit]');
        if (o.after) await o.after(page, baseUrl);
        else await page.waitForURL((u) => !u.pathname.startsWith(o.path), { timeout: 60_000 });
        await page.waitForTimeout(1500);
        const state = await context.storageState({ indexedDB: true });
        await context.close();
        return state;
    };
}

export interface Scene {
    page: Page;
    /** Show a caption and hold it. Default hold scales with length so it can be read. Empty text clears it. */
    say(text: string, holdMs?: number): Promise<void>;
    /** Glide the cursor to the element, then click it. */
    click(target: Locator): Promise<void>;
    /** Click the field, then type like a person. */
    type(target: Locator, text: string): Promise<void>;
    /** Pulse a red ring around the element for `holdMs` (default 1500) without clicking it — "look here". */
    highlight(target: Locator, holdMs?: number): Promise<void>;
    pause(ms: number): Promise<void>;
    /** Close the context so the video is flushed, and return the final .webm path. */
    finish(): Promise<string>;
}

export interface SceneOptions {
    /** File name stem of the produced video, e.g. `V01-admin`. */
    name: string;
    /** Passed to `login`; omit for public pages. */
    who?: string;
    size?: { width: number; height: number };
    /** Path opened after sign-in (relative to baseUrl). */
    startAt?: string;
    /** Set false for setup work that must not end up on tape. */
    record?: boolean;
    /** Browser permissions to grant, e.g. `clipboard-write` (headless denies clipboard otherwise). */
    permissions?: string[];
    /** Use this state instead of calling `login`. */
    storageState?: StorageState;
}

export async function scene(browser: Browser, options: SceneOptions): Promise<Scene> {
    const size = options.size ?? DESKTOP;
    const storageState =
        options.storageState ?? (options.who && cfg.login ? await cfg.login(browser, options.who, cfg.baseUrl) : undefined);
    const context = await browser.newContext({
        viewport: size,
        ...(storageState ? { storageState } : {}),
        ...(cfg.locale ? { locale: cfg.locale } : {}),
        ...(options.permissions ? { permissions: options.permissions } : {}),
        ...(options.record === false ? {} : { recordVideo: { dir: rawDir(), size } }),
    });
    await context.addInitScript(overlay());
    const page = await context.newPage();
    // Caught silently here, not failed on: a spinner's transient 401 or a blocked analytics beacon is not
    // the bug a demo video is meant to surface. They land in `<name>.issues.log` for a human to triage.
    const issues: string[] = [];
    page.on('pageerror', (e) => issues.push(`[pageerror] ${e.message}`));
    page.on('console', (msg) => {
        if (msg.type() === 'error') issues.push(`[console] ${msg.text()}`);
    });
    page.on('response', (res) => {
        if (res.status() >= 400) issues.push(`[http ${res.status()}] ${res.request().method()} ${res.url()}`);
    });
    await paint(page);
    if (options.startAt) await page.goto(`${cfg.baseUrl}${options.startAt}`, { waitUntil: 'commit' });

    const pause = (ms: number) => page.waitForTimeout(ms);
    const click = async (target: Locator) => {
        await target.scrollIntoViewIfNeeded();
        const box = await target.boundingBox();
        if (!box) throw new Error('Target has no bounding box');
        await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2, { steps: 24 });
        await pause(250);
        await target.click();
    };
    return {
        page,
        pause,
        click,
        say: async (text, holdMs) => {
            await page.evaluate((t) => (window as unknown as { __say(t: string): void }).__say(t), text);
            await pause(text ? (holdMs ?? Math.max(1500, text.length * 55)) : (holdMs ?? 0));
        },
        type: async (target, text) => {
            await click(target);
            await page.keyboard.type(text, { delay: 80 });
        },
        highlight: async (target, holdMs) => {
            await target.scrollIntoViewIfNeeded();
            const box = await target.boundingBox();
            if (!box) throw new Error('Target has no bounding box');
            const pad = 6;
            await page.evaluate(
                ([x, y, w, h]) => (window as unknown as { __highlight(x: number, y: number, w: number, h: number): void }).__highlight(x, y, w, h),
                [box.x - pad, box.y - pad, box.width + pad * 2, box.height + pad * 2] as [number, number, number, number],
            );
            await pause(holdMs ?? 1500);
            await page.evaluate(() => (window as unknown as { __clearHighlight(): void }).__clearHighlight());
        },
        finish: async () => {
            const video = page.video();
            let endsAt = 0;
            if (video) {
                await paint(page);
                endsAt = Date.now();
                await page.waitForTimeout(200);
            }
            await context.close();
            if (issues.length) {
                const log = join(outDir(), `${options.name}.issues.log`);
                writeFileSync(log, issues.join('\n'));
                console.warn(`ISSUES  ${options.name}: ${issues.length} console/network error(s) — see ${log}`);
            }
            if (!video) return '';
            const dest = join(outDir(), `${options.name}.webm`);
            renameSync(await video.path(), dest);
            endTimes.set(dest, endsAt);
            return dest;
        },
    };
}
