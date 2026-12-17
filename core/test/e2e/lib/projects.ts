/**
 * Project helpers for E2E tests: a researcher makes a new project with one
 * study in it, so a spec never depends on what earlier runs left behind.
 */

import { Page, expect } from '@playwright/test';
import { snapshotCardTestids, pickNewCardTestid } from './cards';
import { gotoLiveView } from './liveview';

const CREATE_PROJECT = "[data-testid='create-first-project-button'], [data-testid='create-project-button']";
const ADD_ITEM = "[data-testid='create-first-item-button'], [data-testid='add-item-button']";

/** Makes a new project on the Projects page and opens it. */
export async function createProject(page: Page): Promise<void> {
  await gotoLiveView(page, '/project', { requireConnection: true });
  const create = page.locator(CREATE_PROJECT).first();
  await expect(create).toBeVisible({ timeout: 10000 });

  const before = await snapshotCardTestids(page);
  await create.click();
  const card = await pickNewCardTestid(page, before);
  await page.locator(`[data-testid='${card}']`).click();
  await expect(page.locator(ADD_ITEM).first()).toBeVisible({ timeout: 10000 });
}

/** Opens the Add item dialog of the open project. */
export async function openAddItem(page: Page): Promise<void> {
  await page.locator(ADD_ITEM).first().click();
  await expect(page.locator("[data-testid='create-item-button']")).toBeVisible({ timeout: 5000 });
}

/**
 * Adds a study made from `template` (such as `questionnaire`, the Panl study)
 * to the open project and opens it. Returns the path of its content page.
 */
export async function addStudy(page: Page, template: string): Promise<string> {
  const before = await snapshotCardTestids(page);
  await openAddItem(page);
  await page.locator(`[data-testid='selector-item-${template}']`).click();
  await page.locator("[data-testid='create-item-button']").click();

  const card = await pickNewCardTestid(page, before);
  await page.locator(`[data-testid='${card}']`).click();
  await page.waitForURL(/\/assignment\/\d+\/content/, { timeout: 15000 });
  return new URL(page.url()).pathname;
}
