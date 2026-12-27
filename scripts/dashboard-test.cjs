const {chromium}=require('../.tools/node_modules/playwright');
(async()=>{
  const browser=await chromium.launch({channel:'chrome'});
  try {
    const p=await browser.newPage({viewport:{width:1360,height:965}});
    await p.goto('http://127.0.0.1:3030/d/parcelguard/shipping?from=now-5m&to=now&kiosk');
    await p.getByText('Valid quotes',{exact:true}).waitFor({timeout:30000});
    await p.waitForFunction(()=>/Valid quotes\s+[0-9]/.test(document.body.innerText),null,{timeout:20000});
    await p.screenshot({path:'docs/images/grafana.png',fullPage:true});
    console.log((await p.innerText('body')).slice(-500));
  }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
