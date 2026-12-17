import { test, expect } from '@playwright/test';
import { fixture, asCreators, gotoLiveView, clickTab, ONCE_PER_RUN } from './lib';
import { createProject, addStudy } from './lib/projects';

/**
 * Panel members by CSV (UC-SENSE-12), happy path on a deployed Next.
 *
 * A researcher in the Eyra organisation makes an Eyra study with a
 * questionnaire at the organisation's survey host, imports panel members
 * from a CSV with `sub,label`, and finds the subs in the progress export.
 *
 * Needs the test survey host ("Test survey host", an Alliance with a panel
 * sign-in) in the Eyra organisation, as on dev; /api/e2e/setup then makes the
 * researcher its member (PanelFixtures). Elsewhere it skips.
 * The subs are the same every run, so no new panel accounts pile up.
 */

const RESEARCHER = fixture('panel_researcher_email');
const SURVEY_HOST_ID = fixture('survey_host_id');
const FIXTURE_ERROR = fixture('panel_fixture_error');

const IMPORT = "[data-testid='panel-import']";
const SUBS = ['e2e-panel-member-1', 'e2e-panel-member-2'];

test.describe('Panel members by CSV', () => {
  test.skip(({ browserName }) => browserName !== 'chromium', ONCE_PER_RUN);
  test.skip(
    !FIXTURE_ERROR && (!RESEARCHER || !SURVEY_HOST_ID),
    'no "Test survey host" (Alliance with a panel sign-in) in the Eyra organisation on this environment'
  );
  test.setTimeout(60000);
  test.use({ actionTimeout: 10000 });

  test('imports sub,label and the progress export lists the subs', async ({ browser }) => {
    expect(FIXTURE_ERROR, 'the panel fixtures of /api/e2e/setup failed').toBe('');

    await asCreators(browser, [RESEARCHER], async ([researcher]) => {
      await createProject(researcher);
      const study = await addStudy(researcher, 'eyra_study');

      // The questionnaire goes to the survey host: the panel to import into.
      await gotoLiveView(researcher, study, { requireConnection: true });
      await clickTab(researcher, 'assignment-tab-workflow');
      const block = researcher.locator(`[data-testid='add-library-item-alliance_questionnaire_${SURVEY_HOST_ID}']`);
      const items = researcher.locator("[data-testid^='workflow-item-']");
      const before = await items.count();
      await block.click();
      await expect(items).toHaveCount(before + 1, { timeout: 5000 });

      await gotoLiveView(researcher, `${study}?tab=participants`, { requireConnection: true });
      const panelImport = researcher.locator(IMPORT);
      await expect(panelImport).toBeVisible({ timeout: 10000 });

      const csv = `sub,label\n${SUBS[0]},E2E batch\n${SUBS[1]},\n`;
      await panelImport.locator("input[type='file']").setInputFiles({
        name: 'e2e-members.csv',
        mimeType: 'text/csv',
        buffer: Buffer.from(csv),
      });
      await expect(researcher.locator("[data-testid='panel-import-preview']")).toBeVisible({ timeout: 10000 });
      await panelImport.locator("[phx-click='confirm']").click();
      await expect(researcher.locator("[data-testid='panel-import-result']")).toBeVisible({ timeout: 10000 });

      // The export of the study's progress has a row per sub.
      const id = study.match(/\/assignment\/(\d+)/)![1];
      const response = await researcher.request.get(`/assignment/${id}/export-progress`);
      expect(response.ok()).toBeTruthy();
      const exported = await response.text();
      for (const sub of SUBS) expect(exported).toContain(sub);
    });
  });
});
