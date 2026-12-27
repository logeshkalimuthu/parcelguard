'use strict';
const $ = id => document.getElementById(id);
const money = paise => (paise / 100).toLocaleString('en-IN', {style:'currency', currency:'INR'});
const text = (id, value) => { $(id).textContent = value; };
const offline = typeof Go === 'function';
let lab = false, seq = 0;
async function api(path, body){
  const response = await fetch('api/'+path, body ? {
    method:'POST',headers:{'Content-Type':'application/json'}, body:JSON.stringify(body)
  } : {});
  const data = await response.json();
  if(!response.ok) throw Error(typeof data === 'string' ? data : 'Request failed');
  return data;
}
function navigate(){
  const testing = lab && location.hash === '#lab';
  $('quote').hidden = testing;
  $('lab').hidden = !testing;
  for(const a of document.querySelectorAll('nav a')){
    if(a.hash === (testing ? '#lab' : '#quote')) a.setAttribute('aria-current','page');
    else a.removeAttribute('aria-current');
  }
}
window.addEventListener('hashchange',navigate);
function highlight(){
  document.querySelectorAll('.presets button').forEach(b=>{
    b.classList.toggle('on',parseFloat(b.textContent) === Number($('weight').value));
  });
}
function changed(){
  seq++;
  highlight();
  text('ticketfoot','Details changed · Calculate to update');
  for(const id of ['total','base','cost','extra','tax']) text(id,'—');
  text('eta','');
  text('code',$('to').value);
  text('city',$('to').selectedOptions[0].textContent);
}
async function calculate(){
  const request = ++seq;
  text('error','');
  highlight();
  const parcel = {to:$('to').value,grams:Math.round(Number($('weight').value)*1000),service:$('rates').elements.speed.value};
  try{
    const q = offline ? JSON.parse(window.parcelPrice(JSON.stringify(parcel))) : await api('quote',parcel);
    if(request!==seq) return;
    if(!q) throw Error('Invalid parcel details');
    for(const [id,key] of [['base','base'],['cost','weight'],['extra','express'],['tax','tax'],['total','total']]){
      text(id,money(q[key+'Paise']));
    }
    text('code',parcel.to);
    text('city',$('to').selectedOptions[0].textContent);
    text('eta',q.days+' business day'+(q.days!==1?'s':''));
    text('ticketfoot','Demo rates · First 0.5 kg included');
  }catch(err){
    if(request!==seq)return;
    changed();
    text('error','Unable to calculate. '+err.message);
  }
}
$('rates').oninput = changed;
$('rates').onsubmit = e=>{e.preventDefault();calculate();};
$('rates').onreset = ()=>setTimeout(calculate,0);
for(const b of document.querySelectorAll('.presets button')){
  b.onclick=()=>{$('weight').value=parseFloat(b.textContent);changed();};
}
function explain(){
  text('hint',{
    clean:'All five quotes should match. The candidate should stay active.',
    heavy:'Only express parcels over 20 kg cost ₹10 too much. The preview misses it. The final check should trigger a rollback.',
    overcharge:'Every quote costs ₹10 too much. The preview should block promotion.',
    slow:'Each quote takes at least 850 ms. The preview should exceed its 750 ms limit.'
  }[$('scenario').value]);
}
$('scenario').onchange = explain;
explain();
function row(name, detail, pass, label){
  const line=document.createElement('div'), left=document.createElement('div');
  const info=document.createElement('small'), result=document.createElement('b');
  left.textContent=name; info.textContent=detail; left.append(info);
  line.className=pass?'check':'check fail';result.textContent=label;
  line.append(left,result);$('checks').append(line);
}
$('run').onclick=async()=>{
  $('run').disabled=$('scenario').disabled=true;
  text('decision','Testing…');text('serving','Checking price, delivery time and latency');text('checks','');
  try{
    const report=await api('rehearse',{scenario:$('scenario').value});
    text('decision',report.verdict[0].toUpperCase()+report.verdict.slice(1));
    text('serving',report.verdict==='recovery failed'?'Stable route failed verification':
      report.serving==='green'?'Green is serving traffic':'Blue is serving traffic · 5 recovery checks passed');
    const count=report.preview.filter(r=>r.pass).length;
    row('Preview',count+' of 4 quotes passed',count===4,count===4?'Pass':'Fail');
    for(const r of report.active || report.preview.filter(x=>!x.pass)){
      row(r.name,r.detail+' · '+r.ms.toFixed(1)+' ms',r.pass,r.pass?'Pass':'Fail');
    }
  }catch(e){text('decision','Test unavailable');text('serving',e.message);}
  finally{$('run').disabled=$('scenario').disabled=false;}
};
(async()=>{
  try{
    if(offline){
      $('metrics').href='https://github.com/logeshkalimuthu/parcelguard';
      text('metrics','Source & release tests ↗');
      const go=new Go();
      const bytes=await (await fetch('pricing.wasm')).arrayBuffer();
      const module=await WebAssembly.instantiate(bytes,go.importObject);
      go.run(module.instance);
      text('mode','ParcelGuard / Go WebAssembly');
      text('status','Browser demo');
    }else{
      const info=await api('info');
      lab=info.lab;
      $('tab').hidden=!lab;
      text('mode','ParcelGuard / '+info.release.slice(0,14));
      text('status','API online');
    }
    $('status').classList.add('ok');
    navigate(); await calculate();
  }catch(err){text('status','Unavailable');text('error','Check the connection and reload the page.');}
})();
