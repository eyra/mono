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
 * Runs `body` with a page per creator account in `emails`, each in a browser
 * context of its own, and closes the contexts afterwards, also when it fails.
 */
export async function asCreators(
  browser: Browser,
  emails: string[],
  body: (pages: Page[]) => Promise<void>
): Promise<void> {
  const pages: Page[] = [];
  try {
    for (const email of emails) pages.push(await signedInPage(browser, email));
    await body(pages);
  } finally {
    await Promise.all(pages.map((page) => page.context().close()));
  }
}

/**
 * /api/e2e/setup resets the fixtures once per run, in global-setup. A spec
 * that changes them can only run once per run: in one browser, without retries.
 */
export const ONCE_PER_RUN = 'changes the E2E fixtures, which are reset once per run: Chromium only';

/**
 * The value /api/e2e/setup returned for `key`, which global-setup exposes as
 * `E2E_<KEY>`; an empty string when setup didn't return it.
 */
export function fixture(key: string): string {
  return process.env[`E2E_${key.toUpperCase()}`] || '';
}
