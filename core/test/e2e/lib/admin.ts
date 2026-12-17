/**
 * Admin helpers for E2E tests: support's pages on Admin.
 */

import { Page, expect } from '@playwright/test';
import { gotoLiveView } from './liveview';

/** Opens the Licenses tab of `email`'s dialog on Admin → Users. */
export async function openLicenses(admin: Page, email: string): Promise<void> {
  await gotoLiveView(admin, '/admin/config?tab=account', { requireConnection: true });
  const search = admin.locator("[data-testid='account-view'] input[name='query']");
  await expect(search).toBeVisible({ timeout: 10000 });
  await search.fill(email);

  const row = admin.locator("[data-testid='user-list'] tr", { hasText: email });
  await expect(row).toHaveCount(1, { timeout: 5000 });
  await row.locator("[phx-click='manage_user']").click();
  await expect(admin.locator("[data-testid='user-modal']")).toBeVisible({ timeout: 5000 });
  await admin.locator("[data-testid='user-tab-licenses']").click();
  await expect(admin.locator("[data-testid='user-licenses']")).toBeVisible({ timeout: 5000 });
}

/** Saves the Licenses tab and waits until the dialog closed. */
export async function saveLicenses(admin: Page): Promise<void> {
  await admin.locator("[data-testid='licenses-save']").click();
  await expect(admin.locator("[data-testid='user-modal']")).toBeHidden({ timeout: 5000 });
}
