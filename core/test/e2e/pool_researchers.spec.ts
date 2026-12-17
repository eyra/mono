import { test, expect, Page } from '@playwright/test';
import { fixture, signedInPage, gotoLiveView, missingFeaturesReason } from './lib';
import { createProject, openAddItem } from './lib/projects';

/**
 * Pool researchers and the Panl study (UC-LINK-04/05), happy path on a
 * deployed Next.
 *
 * The Panl pool's manager (here support, who may manage every pool) invites a
 * researcher by email on the pool's Researchers tab; the researcher then finds
 * "Panl study" under Add item. Removed from the list, it's gone again.
 *
 * /api/e2e/setup starts the researcher off the Panl researcher list
 * (AccessFixtures).
 */

const ADMIN = fixture('admin_email');
const RESEARCHER = fixture('pool_researcher_email');
const PANL_POOL_ID = fixture('panl_pool_id');

const EDITOR = '#researchers_editor';
const PANL_STUDY = "[data-testid='selector-item-questionnaire']";

async function openResearchers(admin: Page): Promise<void> {
  await gotoLiveView(admin, `/pool/${PANL_POOL_ID}/content?tab=researchers`, { requireConnection: true });
  await expect(admin.locator(`${EDITOR}_search_bar_form input[name='query']`)).toBeVisible({ timeout: 10000 });
}

/** The researcher's Add item dialog in a new project; returns with it open. */
async function addItemDialog(researcher: Page): Promise<void> {
  await createProject(researcher);
  await openAddItem(researcher);
}

test.describe('Pool researchers and the Panl study', () => {
  test.skip(!!missingFeaturesReason('panl'), missingFeaturesReason('panl'));
  test.skip(!ADMIN || !RESEARCHER || !PANL_POOL_ID, 'pool fixtures not provided by /api/e2e/setup');
  // Two users and several pages: longer than the 30s default.
  test.setTimeout(90000);
  test.use({ actionTimeout: 10000 });

  test('an invited researcher gets the Panl study; removed, it is gone', async ({ browser }) => {
    const admin = await signedInPage(browser, ADMIN);
    const researcher = await signedInPage(browser, RESEARCHER);

    // Not on the list: no Panl study.
    await addItemDialog(researcher);
    await expect(researcher.locator(PANL_STUDY)).toHaveCount(0);

    // The manager invites the researcher by their email address.
    await openResearchers(admin);
    await admin.locator(`${EDITOR}_search_bar_form input[name='query']`).fill(RESEARCHER);
    await admin.locator(`${EDITOR} [phx-click='add']`).click();
    const row = admin.locator(`${EDITOR} table tr`, { hasText: RESEARCHER });
    await expect(row).toBeVisible({ timeout: 5000 });

    await addItemDialog(researcher);
    await expect(researcher.locator(PANL_STUDY)).toBeVisible();

    // Removed (Remove, then confirm with the same button): the Panl study is gone.
    const id = await row.locator("[phx-click='remove']").getAttribute('phx-value-item');
    const remove = admin.locator(`${EDITOR} [phx-click='remove'][phx-value-item='${id}']`);
    await remove.click();
    await expect(admin.locator(`${EDITOR} [phx-click='cancel_remove'][phx-value-item='${id}']`)).toBeVisible();
    await remove.click();
    await expect(row).toHaveCount(0, { timeout: 5000 });

    await addItemDialog(researcher);
    await expect(researcher.locator(PANL_STUDY)).toHaveCount(0);

    await admin.context().close();
    await researcher.context().close();
  });
});
