/**
 * Screenshot capture for the report.
 * Uses Playwright Chromium to grab the HDP service UIs we cite in the rapport.
 *
 * Saved to project/screenshots/<name>.png
 *
 * Usage : node capture-screenshots.js
 */

const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const OUT_DIR = path.resolve(__dirname, '..', 'screenshots');
const AMBARI_USER = 'raj_ops';
const AMBARI_PASS = 'raj_ops';

const SHOTS = [
  {
    name: '01-ambari-services',
    url: 'http://localhost:8080/#/main/dashboard/metrics',
    label: 'Ambari dashboard',
    waitMs: 15000,
    fullPage: true,
    formLogin: {
      loginUrl: 'http://localhost:8080/#/login',
      usernameSel: 'input[type="text"]',
      passwordSel: 'input[type="password"]',
      submitSel: 'button[type="submit"], .login-btn, button.btn-success',
      username: AMBARI_USER,
      password: AMBARI_PASS,
      preFillWaitMs: 10000,
      postSubmitWaitMs: 10000,
    },
  },
  {
    name: '02-hdfs-namenode',
    url: 'http://localhost:50070/dfshealth.html',
    label: 'HDFS NameNode UI',
    waitMs: 3000,
    fullPage: true,
  },
  {
    name: '03-yarn-resourcemanager',
    url: 'http://localhost:8088/cluster/nodes',
    label: 'YARN ResourceManager cluster nodes',
    waitMs: 3000,
    fullPage: true,
  },
  {
    name: '04-zeppelin-notes-list',
    url: 'http://localhost:9995/#/notebook',
    label: 'Zeppelin notes list',
    waitMs: 6000,
    fullPage: true,
  },
  {
    name: '05-zeppelin-notebook-1',
    url: 'http://localhost:9995/#/notebook/2MR4YR81P',
    label: 'Notebook 1 (ingestion + benchmark)',
    waitMs: 8000,
    fullPage: true,
  },
  {
    name: '06-zeppelin-notebook-2',
    url: 'http://localhost:9995/#/notebook/2MSVRBGRE',
    label: 'Notebook 2 (ML pipeline)',
    waitMs: 8000,
    fullPage: true,
  },
  {
    name: '07-yarn-application',
    url: 'http://localhost:8088/cluster/apps/FINISHED',
    label: 'YARN finished applications (incl. ASHRAE train job)',
    waitMs: 4000,
    fullPage: true,
  },
];

async function capture() {
  if (!fs.existsSync(OUT_DIR)) fs.mkdirSync(OUT_DIR, { recursive: true });

  const browser = await chromium.launch({ headless: true });
  try {
    for (const s of SHOTS) {
      console.log(`\n→ ${s.label}\n  ${s.url}`);
      const context = await browser.newContext({
        viewport: { width: 1600, height: 1000 },
        httpCredentials: s.httpAuth || undefined,
      });
      const page = await context.newPage();

      if (s.formLogin) {
        try {
          await page.goto(s.formLogin.loginUrl, { waitUntil: 'networkidle', timeout: 45000 });
          await page.waitForTimeout(s.formLogin.preFillWaitMs || 4000);
          // Try multiple selector variants in turn
          const userSels = s.formLogin.usernameSel.split(/,\s*/);
          const passSels = s.formLogin.passwordSel.split(/,\s*/);
          const submitSels = s.formLogin.submitSel.split(/,\s*/);
          let filled = false;
          for (const us of userSels) {
            try { await page.fill(us, s.formLogin.username, { timeout: 5000 }); filled = true; break; } catch {}
          }
          if (!filled) throw new Error('no username field found');
          for (const ps of passSels) {
            try { await page.fill(ps, s.formLogin.password, { timeout: 5000 }); break; } catch {}
          }
          for (const ss of submitSels) {
            try { await page.click(ss, { timeout: 5000 }); break; } catch {}
          }
          await page.waitForTimeout(s.formLogin.postSubmitWaitMs || 5000);
        } catch (e) {
          console.log(`  form login warning: ${e.message.split('\n')[0]}`);
        }
      }

      try {
        await page.goto(s.url, { waitUntil: 'domcontentloaded', timeout: 30000 });
      } catch (e) {
        console.log(`  navigation warning: ${e.message.split('\n')[0]}`);
      }
      await page.waitForTimeout(s.waitMs);
      const outPath = path.join(OUT_DIR, `${s.name}.png`);
      try {
        await page.screenshot({ path: outPath, fullPage: s.fullPage });
        const sz = (fs.statSync(outPath).size / 1024).toFixed(0);
        console.log(`  saved: ${outPath} (${sz} KB)`);
      } catch (e) {
        console.log(`  capture failed: ${e.message.split('\n')[0]}`);
      }
      await context.close();
    }
  } finally {
    await browser.close();
  }
  console.log('\nDone. Screenshots in:', OUT_DIR);
}

capture().catch(err => { console.error('Fatal:', err); process.exit(1); });
