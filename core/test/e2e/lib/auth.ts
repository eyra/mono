/**
 * Sign-in helpers for E2E tests.
 *
 * The E2E accounts sign in with a password (`password_sign_in` feature).
 * Each user of a spec gets a browser context of their own, so a spec can
 * switch between, say, an admin and a researcher without signing out.
 */

import { Browser, Page, expect } from '@playwright/test';

export type Role = 'creator' | 'participant';

/** The password of every account /api/e2e/setup provides. */
export const E2E_PASSWORD = process.env.E2E_RESEARCHER_PASSWORD || 'E2ETestPassword123!';

/** Signs in on the sign-in page's tab for `role` and waits until the page left it. */
export async function signIn(page: Page, email: string, role: Role = 'creator'): Promise<void> {
  await page.goto(`/user/signin?tab=${role}`);
  const panel = page.locator(`#account_signin-tab_panel_${role}`);
  const emailInput = panel.locator("[data-testid='signin-email-input']");
  await expect(emailInput).toBeVisible({ timeout: 10000 });

  await emailInput.fill(email);
  await panel.locator("[data-testid='signin-password-input']").fill(E2E_PASSWORD);
  await panel.locator("[data-testid='signin-submit-button']").click();
  await page.waitForURL((url) => !url.pathname.startsWith('/user/signin'), { timeout: 15000 });
}

/** A new browser context, signed in as `email`; close it with `page.context().close()`. */
export async function signedInPage(browser: Browser, email: string, role: Role = 'creator'): Promise<Page> {
  const context = await browser.newContext();
  const page = await context.newPage();
  await signIn(page, email, role);
  return page;
}

/**
 * The value /api/e2e/setup returned for `key`, which global-setup exposes as
 * `E2E_<KEY>`; an empty string when setup didn't return it.
 */
export function fixture(key: string): string {
  return process.env[`E2E_${key.toUpperCase()}`] || '';
}
