import { readFileSync } from 'node:fs';
import { configure, formLogin } from './stage.ts';

/**
 * Project wiring: the only file that knows this app. Import it first in every spec (`import './support/project.ts'`).
 * Credentials come from a git-ignored file or env at call time; never hardcode, log or commit them.
 */
const ACCOUNTS_FILE = process.env['DEMO_ACCOUNTS_FILE'] ?? '';

/** Role -> account. Replace with the real test accounts of the target app. */
export const WHO = {
    admin: 'admin@example.test',
    staff: 'staff@example.test',
} as const;

const passwordOf = (email: string): string => {
    if (!ACCOUNTS_FILE) throw new Error('Set DEMO_ACCOUNTS_FILE to a git-ignored file with `| email | password |` rows');
    const row = readFileSync(ACCOUNTS_FILE, 'utf8').split('\n').find((l) => l.startsWith(`| ${email} |`));
    if (!row) throw new Error(`No row for ${email} in ${ACCOUNTS_FILE}`);
    return row.split('|')[2].trim();
};

configure({
    baseUrl: process.env['DEMO_BASE_URL'] ?? 'http://localhost:3000',
    locale: 'en-US',
    hideCss: '',
    // Remove `login` for public pages. SSO with tenant pickers: pass `after` to formLogin and click through.
    login: formLogin({ path: '/login', credentials: (who) => ({ username: who, password: passwordOf(who) }) }),
});
