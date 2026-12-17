import { test, expect } from '@playwright/test';
import { fixture, asCreators, gotoLiveView, clickTab, ONCE_PER_RUN } from './lib';

/**
 * Institute and members (UC-LINK-01), happy path on a deployed Next.
 *
 * Support marks an organisation as a research institute and adds a member by
 * email; the Members tab shows who added them.
 *
 * /api/e2e/setup starts the organisation as no research institute, without
 * members (AccessFixtures).
 */

const ADMIN = fixture('admin_email');
const ADMIN_LABEL = fixture('admin_label');
const MEMBER = fixture('institute_member_email');
const ORG_ID = fixture('institute_candidate_id');

const EDITOR = '#members_editor';

test.describe('Institute and members', () => {
  test.skip(({ browserName }) => browserName !== 'chromium', ONCE_PER_RUN);
  test.skip(!ADMIN || !ADMIN_LABEL || !MEMBER || !ORG_ID, 'institute fixtures not provided by /api/e2e/setup');
  test.use({ actionTimeout: 10000 });

  test('support marks a research institute and adds a member, shown with who added them', async ({ browser }) => {
    await asCreators(browser, [ADMIN], async ([admin]) => {
      await gotoLiveView(admin, `/org/node/${ORG_ID}`, { requireConnection: true });
      await clickTab(admin, 'org-tab-node');
      await admin.locator("[data-testid='research-institute-checkbox']").click();
      await expect(admin.locator("[data-testid='research-institute-note']")).toBeVisible({ timeout: 5000 });

      await clickTab(admin, 'org-tab-users');
      await admin.locator(`${EDITOR}_search_bar_form input[name='query']`).fill(MEMBER);
      await admin.locator(`${EDITOR} [phx-click='add']`).click();

      // The member's row on the list, with its Remove, shows once the add is saved.
      const row = admin.locator(`${EDITOR} tr`, { hasText: MEMBER }).filter({ has: admin.locator("[phx-click='remove']") });
      await expect(row).toBeVisible({ timeout: 5000 });
      await expect(row).toContainText(ADMIN_LABEL);
    });
  });
});
