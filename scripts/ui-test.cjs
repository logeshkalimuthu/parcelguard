// npm install --prefix .tools playwright
const { chromium } = require('../.tools/node_modules/playwright');
const assert = require('node:assert/strict');
const fs = require('node:fs');
(async () => {
  const url = process.argv[2] || 'http://127.0.0.1:8080/';
  const live = url.startsWith('https:');
  const browser = await chromium.launch({ channel: process.env.BROWSER_CHANNEL || 'chrome' });
  try {
    const p = await browser.newPage({viewport:{width:1360,height:900}});
    const errors = [];
    p.on('pageerror', err=>errors.push(err.message));
    await p.goto(url);
    await p.getByText('₹148.68',{exact:true}).waitFor({timeout:15000});
    fs.mkdirSync('docs/images',{recursive:true});
    await p.screenshot({path:'docs/images/'+(live?'demo':'desk')+'.png',fullPage:true});
    await p.selectOption('#to','DEL');
    await p.fill('#weight','30');
    await p.check('input[value=express]');
    await p.click('button[type=submit]');
    await p.getByText('₹1,708.64',{exact:true}).waitFor({timeout:5000});
    await p.setViewportSize({width:375,height:812});
    assert(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
    if(!live){
      await p.click('#tab');
      await p.click('#run');
      await p.getByText('Rolled back',{exact:true}).waitFor();
      assert(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
      await p.setViewportSize({width:1360,height:900});
      await p.screenshot({path:'docs/images/rollback.png',fullPage:true});
      await p.selectOption('#scenario','clean');
      await p.click('#run');
      await p.getByText('Promoted',{exact:true}).waitFor();
    }
    assert.deepEqual(errors,[]);
    console.log('Browser checks passed',url);
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
