import { test, expect, Page } from '@playwright/test';
import { fixture, asCreators, gotoLiveView, missingFeaturesReason, ONCE_PER_RUN } from './lib';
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
// Every researcher has Data donation: once it shows, the templates have loaded.
const DATA_DONATION = "[data-testid='selector-item-data_donation']";

/** The researcher's Add item dialog in a new project; returns with it open. */
async function addItemDialog(researcher: Page): Promise<void> {
  await createProject(researcher);
  await openAddItem(researcher);
  await expect(researcher.locator(DATA_DONATION)).toBeVisible();
}

test.describe('Pool researchers and the Panl study', () => {
  test.skip(({ browserName }) => browserName !== 'chromium', ONCE_PER_RUN);
  test.skip(!!missingFeaturesReason('panl'), missingFeaturesReason('panl'));
  test.skip(!ADMIN || !RESEARCHER || !PANL_POOL_ID, 'pool fixtures not provided by /api/e2e/setup');
  // Two users and several pages: longer than the 30s default.
  test.setTimeout(90000);
  test.use({ actionTimeout: 10000 });

  test('an invited researcher gets the Panl study; removed, it is gone', async ({ browser }) => {
    await asCreators(browser, [ADMIN, RESEARCHER], async ([admin, researcher]) => {
      // Not on the list: no Panl study.
      await addItemDialog(researcher);
      await expect(researcher.locator(PANL_STUDY)).toHaveCount(0);

      // The manager invites the researcher by their email address. Their row
      // on the list, with its Remove, shows once the invite is saved.
      await gotoLiveView(admin, `/pool/${PANL_POOL_ID}/content?tab=researchers`, { requireConnection: true });
      await admin.locator(`${EDITOR}_search_bar_form input[name='query']`).fill(RESEARCHER);
      await admin.locator(`${EDITOR} [phx-click='add']`).click();
      const remove = admin.locator(`${EDITOR} tr`, { hasText: RESEARCHER }).locator("[phx-click='remove']");
      await expect(remove).toBeVisible({ timeout: 5000 });
      const id = await remove.getAttribute('phx-value-item');

      await addItemDialog(researcher);
      await expect(researcher.locator(PANL_STUDY)).toBeVisible();

      // Removed (Remove, then confirm with the same button): the Panl study is gone.
      const removeById = admin.locator(`${EDITOR} [phx-click='remove'][phx-value-item='${id}']`);
      await removeById.click();
      await expect(admin.locator(`${EDITOR} [phx-click='cancel_remove'][phx-value-item='${id}']`)).toBeVisible();
      await removeById.click();
      await expect(removeById).toHaveCount(0, { timeout: 5000 });

      await addItemDialog(researcher);
      await expect(researcher.locator(PANL_STUDY)).toHaveCount(0);
    });
  });
});
