// usage: node support/probe.ts <path> [who]   e.g. node support/probe.ts /admin/users admin
// Opens the page (signed in as `who` if given, via this project's `login`) and dumps interactive elements:
// tag/role, accessible name, data-testid. Run this before writing a spec: a guessed selector costs a failed
// 60s take, this costs one page load. Does not record (record: false).
import './project.ts';
import { launch, scene } from './stage.ts';

const [path = '/', who] = process.argv.slice(2);

interface Row {
    tag: string;
    role: string;
    name: string;
    testid: string;
}

const browser = await launch();
try {
    const s = await scene(browser, { name: 'probe', who, startAt: path, record: false });
    await s.page.waitForTimeout(1500); // let the SPA render; networkidle can hang on apps that poll
    const rows: Row[] = await s.page.evaluate(() => {
        const sel = 'button, a, input, select, textarea, [role], summary, [contenteditable]';
        return [...document.querySelectorAll(sel)]
            .map((el) => {
                const e = el as HTMLInputElement;
                const name = e.getAttribute('aria-label') || e.innerText?.trim().slice(0, 60) || e.placeholder || e.value || '';
                return { tag: e.tagName.toLowerCase(), role: e.getAttribute('role') ?? '', name, testid: e.getAttribute('data-testid') ?? '' };
            })
            .filter((r) => r.name || r.testid);
    });
    console.log(`${s.page.url()}  (${rows.length} elements)`);
    for (const r of rows) console.log(`  <${r.tag}${r.role ? ` role=${r.role}` : ''}> "${r.name}"${r.testid ? ` data-testid=${r.testid}` : ''}`);
    await s.finish();
} finally {
    await browser.close();
}
