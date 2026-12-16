import { sideBySide } from '../support/compose.ts';
import { launch, PHONE, scene } from '../support/stage.ts';
import { WHO } from '../support/project.ts';

// One spec = one video = one story (30-60 s). Name: Vnn-topic. Run: node specs/Vnn-topic.ts
const NAME = 'V00-example';

const browser = await launch();
try {
    // Every actor is its own scene (own context, own recording). Setup that must not show: { record: false }.
    const admin = await scene(browser, { name: `${NAME}-admin`, who: WHO.admin, startAt: '/' });
    const staff = await scene(browser, { name: `${NAME}-staff`, who: WHO.staff, size: PHONE, startAt: '/' });

    // Wait for the real ready signal first, otherwise the tape opens on a spinner.
    await admin.page.getByRole('heading').first().waitFor({ timeout: 60_000 });

    await Promise.all([admin.say('Admin on the desktop', 2000), staff.say('Staff on the phone', 2000)]);

    await admin.say('Say what the viewer is about to SEE, then do it');
    await admin.click(admin.page.getByRole('button', { name: 'Save' }));
    // Cross-actor effects arrive late (polling, websockets): wait for the effect, then caption what is on screen.
    await staff.page.getByText('Saved').waitFor({ timeout: 25_000 });
    await staff.say('Describe the state you OBSERVED, not the one you expected');

    const [left, right] = await Promise.all([admin.finish(), staff.finish()]);
    console.log('VIDEO', sideBySide([left, right], NAME));
} finally {
    await browser.close();
}
