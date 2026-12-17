import { test, expect, Page } from '@playwright/test';
import { fixture, asCreators, gotoLiveView, missingFeaturesReason } from './lib';

/**
 * Announcements (UC-NEXT-04/05), happy path on a deployed Next.
 *
 * Support writes an announcement for one person, themselves, and publishes
 * it. It shows on their Desktop as unread; opened, it no longer is. Copy as
 * new on the overview opens a new draft with the same text.
 *
 * The announcements go to the E2E admin only and nothing is emailed;
 * /api/e2e/setup removes them on the next run (AccessFixtures).
 */

const ADMIN = fixture('admin_email');

const FORM = "[data-testid='announcement-form']";

async function openOverview(admin: Page): Promise<void> {
  await gotoLiveView(admin, '/admin/config?tab=announcements', { requireConnection: true });
  await expect(admin.locator("[data-testid='new-announcement-button']")).toBeVisible({ timeout: 10000 });
}

test.describe('Announcements', () => {
  test.skip(!!missingFeaturesReason('announcements'), missingFeaturesReason('announcements'));
  test.skip(!ADMIN, 'admin fixture not provided by /api/e2e/setup');
  test.setTimeout(60000);
  test.use({ actionTimeout: 10000 });

  test('support publishes to themselves, it shows unread on the Desktop until opened, and copies as new', async ({ browser }) => {
    await asCreators(browser, [ADMIN], async ([admin]) => {
      const title = `E2E announcement ${Date.now()}`;

      // New: a draft opens at once; every change is saved.
      await openOverview(admin);
      await admin.locator("[data-testid='new-announcement-button']").click();
      await admin.waitForURL(/\/admin\/announcement\/\d+/, { timeout: 10000 });
      const id = admin.url().match(/\/admin\/announcement\/(\d+)/)![1];

      const form = admin.locator(FORM);
      await expect(form).toBeVisible({ timeout: 10000 });
      await form.locator("input[name='announcement[title]']").fill(title);
      await form.locator("input[name='announcement[summary]']").fill('Written by the E2E tests');
      await form.locator('trix-editor').click();
      await admin.keyboard.type('Only the E2E admin receives this.');

      // To one person: support themselves.
      await form.locator("input[name='announcement[audience]'][value='people']").check();
      const search = admin.locator("#announcement_people_search_bar_form input[name='query']");
      await expect(search).toBeVisible({ timeout: 5000 });
      await search.fill(ADMIN);
      await admin.locator("#announcement_people [phx-click='add']").click();
      // Their row on the list, with its Remove, shows once it's saved.
      const person = admin.locator('#announcement_people tr', { hasText: ADMIN }).locator("[phx-click='remove']");
      await expect(person).toBeVisible({ timeout: 5000 });

      await admin.locator("[data-testid='publish-announcement-button']").click();
      await expect(admin.locator("[data-testid='announcement-published-notice']")).toBeVisible({ timeout: 5000 });

      // On the Desktop: unread until opened.
      const item = admin.locator(`#desktop_section_announcements #announcement_item_${id}`);
      await gotoLiveView(admin, '/desktop', { requireConnection: true });
      await expect(item).toHaveAttribute('data-unread', 'true', { timeout: 10000 });
      await expect(item.locator("[data-testid='announcement-unread']")).toBeVisible();

      await item.click();
      await expect(admin.locator("[data-testid='announcement-title']")).toContainText(title, { timeout: 10000 });

      await gotoLiveView(admin, '/desktop', { requireConnection: true });
      await expect(item).toHaveAttribute('data-unread', 'false', { timeout: 10000 });
      await expect(item.locator("[data-testid='announcement-unread']")).toBeHidden();

      // Copy as new: a new draft with the same title.
      await openOverview(admin);
      await admin.locator(`[data-testid='copy-announcement-${id}']`).click();
      await admin.waitForURL((url) => /\/admin\/announcement\/\d+/.test(url.pathname) && !url.pathname.endsWith(`/${id}`), { timeout: 10000 });
      await expect(admin.locator(FORM).locator("input[name='announcement[title]']")).toHaveValue(new RegExp(title));
    });
  });
});
