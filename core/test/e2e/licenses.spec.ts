import { test, expect } from '@playwright/test';
import { fixture, signedInPage, gotoLiveView } from './lib';
import { openLicenses, saveLicenses } from './lib/admin';
import { createProject, addStudy } from './lib/projects';

/**
 * Licenses and publish (UC-LINK-02/03), happy path on a deployed Next.
 *
 * Support (an admin) gives a researcher the Publish license with an end date
 * in the Users dialog; the researcher publishes a study. Support switches the
 * license off; publishing is refused with the reason and a way to the
 * helpdesk. Edge cases (an ended license, several reasons) are unit tests.
 *
 * /api/e2e/setup starts the researcher without any license (AccessFixtures).
 */

const ADMIN = fixture('admin_email');
const RESEARCHER = fixture('license_researcher_email');

const PUBLISH = "[data-testid='publish-button']:visible";
const RETRACT = "[data-testid='retract-button']:visible";

test.describe('Licenses and publish', () => {
  test.skip(!ADMIN || !RESEARCHER, 'license fixtures not provided by /api/e2e/setup');
  // Two users and several pages: longer than the 30s default.
  test.setTimeout(90000);
  test.use({ actionTimeout: 10000 });

  test('support gives Publish with an end date, the researcher publishes; switched off, publishing is refused', async ({ browser }) => {
    const admin = await signedInPage(browser, ADMIN);
    const researcher = await signedInPage(browser, RESEARCHER);

    // Support gives Publish for 90 days.
    await openLicenses(admin, RESEARCHER);
    await admin.locator("[data-testid='license-publish-checkbox']").click();
    await admin.locator("[data-testid='license-publish-period-days_90']").click();
    await saveLicenses(admin);

    // The researcher publishes a new study.
    await createProject(researcher);
    const study = await addStudy(researcher, 'data_donation');
    await researcher.locator(PUBLISH).click();
    await expect(researcher.locator(RETRACT)).toBeVisible({ timeout: 10000 });

    // Support switches Publish off.
    await openLicenses(admin, RESEARCHER);
    await admin.locator("[data-testid='license-publish-checkbox']").click();
    await saveLicenses(admin);

    // Taken offline, the study can't be published again: the reason and the way to the helpdesk show.
    await gotoLiveView(researcher, study, { requireConnection: true });
    await researcher.locator(RETRACT).click();
    await researcher.locator(PUBLISH).click();

    const refusal = researcher.locator("[data-testid='publish-blocked']");
    await expect(refusal).toBeVisible({ timeout: 5000 });
    await expect(refusal.locator("[data-testid='publish-blocked-reason']")).not.toBeEmpty();
    await refusal.locator("[data-testid='publish-helpdesk-button']").click();
    await researcher.waitForURL(/\/support\/helpdesk/, { timeout: 10000 });

    await admin.context().close();
    await researcher.context().close();
  });
});
