import { test, expect, Page } from '@playwright/test';
import { fixture, asCreators, gotoLiveView, clickTab, missingFeaturesReason, ONCE_PER_RUN } from './lib';
import { openLicenses, saveLicenses } from './lib/admin';
import { createProject, addStudy } from './lib/projects';

/**
 * Pay-in check (UC-LINK-03), happy path on a deployed Next.
 *
 * A researcher without a research institute and without the Pay-in license
 * gets both reasons on "Add participants" of a Panl study. Support adds them
 * to a research institute and gives Pay-in; then "Add participants" opens the
 * pay-in form. It stops before paying.
 *
 * /api/e2e/setup starts the researcher on the Panl researcher list, without a
 * license or an institute, and provides the research institute (AccessFixtures).
 */

const ADMIN = fixture('admin_email');
const RESEARCHER = fixture('license_researcher_email');
const INSTITUTE_ID = fixture('research_institute_id');

const ADD_PARTICIPANTS = "[data-testid='pay-add-participants-button']";
const MEMBERS = '#members_editor';

async function openParticipants(researcher: Page, study: string): Promise<void> {
  await gotoLiveView(researcher, `${study}?tab=participants`, { requireConnection: true });
  await expect(researcher.locator(ADD_PARTICIPANTS)).toBeVisible({ timeout: 10000 });
}

test.describe('Pay-in check', () => {
  test.skip(({ browserName }) => browserName !== 'chromium', ONCE_PER_RUN);
  test.skip(!!missingFeaturesReason('panl', 'panl_post_launch'), missingFeaturesReason('panl', 'panl_post_launch'));
  test.skip(!ADMIN || !RESEARCHER || !INSTITUTE_ID, 'pay-in fixtures not provided by /api/e2e/setup');
  // Two users and several pages: longer than the 30s default.
  test.setTimeout(90000);
  test.use({ actionTimeout: 10000 });

  test('without institute and license both reasons show; with them Add participants opens the pay-in form', async ({ browser }) => {
    await asCreators(browser, [ADMIN, RESEARCHER], async ([admin, researcher]) => {
      await createProject(researcher);
      const study = await addStudy(researcher, 'questionnaire');

      // Neither an institute nor the license: two reasons.
      await openParticipants(researcher, study);
      await researcher.locator(ADD_PARTICIPANTS).click();
      const refusal = researcher.locator("[data-testid='pay-in-blocked']");
      await expect(refusal).toBeVisible({ timeout: 5000 });
      await expect(refusal.locator("[data-testid='pay-in-blocked-reason']")).toHaveCount(2);

      // Support adds the researcher to a research institute; the setup left
      // it without members, so the one Remove is theirs once it's saved.
      await gotoLiveView(admin, `/org/node/${INSTITUTE_ID}`, { requireConnection: true });
      await clickTab(admin, 'org-tab-users');
      await admin.locator(`${MEMBERS}_search_bar_form input[name='query']`).fill(RESEARCHER);
      await admin.locator(`${MEMBERS} [phx-click='add']`).click();
      await expect(admin.locator(`${MEMBERS} [phx-click='remove']`)).toHaveCount(1, { timeout: 5000 });

      // ... and gives Pay-in for a year.
      await openLicenses(admin, RESEARCHER);
      await admin.locator("[data-testid='license-pay_in-checkbox']").click();
      await admin.locator("[data-testid='license-pay_in-period-year_1']").click();
      await saveLicenses(admin);

      // Now Add participants opens the pay-in form.
      await openParticipants(researcher, study);
      await researcher.locator(ADD_PARTICIPANTS).click();
      await expect(researcher.locator("[data-testid='pay-in-request-form-aim-input']")).toBeVisible({ timeout: 5000 });
      await expect(researcher.locator("[data-testid='pay-in-blocked']")).toHaveCount(0);
    });
  });
});
