// Run with Node. No live accounts or network requests.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const code = fs.readFileSync(__dirname + '/quota_script.inc', 'utf8').trim().slice(5,-4);
const reset = Math.floor(Date.now()/1000)+3000;
const iso = new Date(reset*1000).toISOString();
async function read(source,origin,reply) {
    const window={};
    const run = new Function('source','window','location','document','fetch','setTimeout','return '+code);
    const fetch = async (url, opts) => {
        assert.equal(opts.credentials,'include');
        assert.equal(opts.redirect,'error');
        return {ok:true,text:async()=>JSON.stringify(reply(url))};
    };
    run(source,window,{origin},{cookie:''},fetch,()=>{});
    await new Promise(resolve=>setImmediate(resolve));
    return JSON.parse(window.__driftReading||'[]');
}
(async()=>{
    assert.deepEqual(await read(3,'https://cursor.com',()=>({individualUsage:{plan:{used:40,limit:200}},billingCycleEnd:iso})),[[-1,80,reset]]);
    assert.deepEqual(await read(3,'https://cursor.com',()=>({isUnified:true,usagePercent:21,nextResetTimestampUtc:iso})),[[10080,79,reset]]);
    const pools=[{poolType:'GXU_WEEKLY',percentageUsed:.7,gxu:{windowRefreshesAt:iso}}];
    assert.deepEqual(await read(4,'https://gemini.google.com',()=>[{data:{viewer:{rpcs:{getUsageInfo:{pools}}}}}]),[[10080,30,reset]]);
    assert.deepEqual(await read(5,'https://home.qwencloud.com',url=>url.endsWith('info.json')?{secToken:'fixture'}:
        {DataV2:{data:JSON.stringify({per5HourPercentage:.14,per5HourResetTime:reset*1000})}}),[[300,86,reset]]);
    assert.deepEqual(await read(4,'https://example.com',()=>assert.fail()),[]);
    console.log('Provider dashboard fixtures passed.');
})();
