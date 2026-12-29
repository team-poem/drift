R"JS((function(){
 const sites=['https://cursor.com','https://gemini.google.com','https://home.qwencloud.com','https://claude.ai'];
 if(location.origin!==sites[source-3])return '';
 if(window.__driftReading)return window.__driftReading;
 if(window.__driftBusy)return '';
 window.__driftBusy=true;
 async function read(url,opts={}){
    const r=await fetch(url,{...opts,credentials:'include',redirect:'error',cache:'no-store'});
    if(!r.ok)throw r.status;
    return JSON.parse((await r.text()).replace(/^\)\]\}'/,''));
 }
 const rows=[];
 function add(minutes,used,time){
    const stamp=typeof time==='number'?time*(time<1e11?1000:1):Date.parse(time);
    if(typeof used==='number' && used>=0 && used<=100 && stamp>Date.now() && stamp-Date.now()<367*86400000)
        rows.push([minutes,Math.floor(100-used+1e-9),Math.floor(stamp/1000)]);
 }
 async function cursor(){
    const summary=await read('https://cursor.com/api/usage-summary');
    const pool=await read('https://cursor.com/api/dashboard/get-sand-usage-status',
        {method:'POST',headers:{'Content-Type':'application/json'},body:'{}'}).catch(()=>null);
    if(pool?.isUnified===true && pool.includedLimitZero!==true)add(10080,pool.usagePercent,pool.nextResetTimestampUtc);
    if(summary.isUnlimited)return;
    for(const plan of [summary.individualUsage?.plan,summary.individualUsage?.overall]){
        if(rows.length || !plan)continue;
        add(-1,plan.totalPercentUsed??(plan.limit>0 && plan.used!=null?Math.min(100,plan.used/plan.limit*100):null),summary.billingCycleEnd);
    }
 }
 async function gemini(){
    const variables={g1Request:{entrypoints:['GEMINI_USAGE_SETTINGS_UPGRADE_BANNER']},
        workspaceRequest:{recommendationsForSurfaceRequests:[]},includeUsageLimits:true};
    const query=new URLSearchParams({query_signature:'2/5lDNmBrHIZkSoin7wYb4bP/STTnKMgWgTsrorauoKeg=',variables:JSON.stringify(variables)});
    const response=await read('https://gemini.google.com/_/BardChatUi/graphql/schemas/GEMINI_WEB_GRAPHQL/executeQuery?'+query);
    for(const item of [].concat(response)){
        const v=item?.data?.viewer;
        if(!v || v.if_can_see_usage_limits===null)continue;
        const pools=(v.if_can_see_usage_limits??v).rpcs?.getUsageInfo?.pools??[];
        for(const p of pools){
            const m={GXU_FIVE_HOURLY:300,GXU_WEEKLY:10080}[p.poolType];
            if(m && typeof p.percentageUsed==='number')add(m,p.percentageUsed*100,p.gxu?.windowRefreshesAt);
        }
    }
 }
 async function qwen(){
    const fields=Object.fromEntries(document.cookie.split('; ').map(pair=>pair.split(/=(.*)/)));
    let token=fields.sec_token;
    if(!token){
        const info=await read('https://home.qwencloud.com/tool/user/info.json');
        token=info.secToken??info.data?.secToken;
    }
    if(!token)return;
    const api='zeldaHttp.apikeyMgr./tokenplan/personal/api/v2/usage',action='IntlBroadScopeAspnGateway',product='sfm_bailian';
    const cornerstoneParam={domain:'home.qwencloud.com',consoleSite:'QWENCLOUD',
        feURL:'https://home.qwencloud.com/billing/subscription/token-plan-individual',
        console:'ONE_CONSOLE',protocol:'V2',productCode:'p_efm',xsp_lang:'en-US',
        feTraceId:crypto.randomUUID(),userNickName:'',userPrincipalName:'','X-Anonymous-Id':fields.cna};
    const params=JSON.stringify({Api:api,V:'1.0',Data:{cornerstoneParam}});
    const body=new URLSearchParams({product,action,region:'ap-southeast-1',language:'en-US',sec_token:token,params});
    const csrf=fields.login_aliyunid_csrf||fields.csrf;
    const headers=csrf?{'x-xsrf-token':csrf,'x-csrf-token':csrf}:{};
    let row=await read('https://cs-data.qwencloud.com/data/api.json?'+new URLSearchParams({action,product,api,_v:'undefined'}),
        {method:'POST',body,headers});
    for(let n=0;n<6;n++){
        if(row.success===false || (row.httpStatusCode??200)!=200)return;
        const data=row.DataV2??row.data;
        if(!data)break;
        row=typeof data==='string'?JSON.parse(data):data;
    }
    for(const [key,m] of [['per5Hour',300],['per1Week',10080],['per1Month',-5]]){
        const val=row[key+'Percentage'];
        if(typeof val==='number')add(m,100*val,row[key+'ResetTime']);
    }
 }
 async function claude(){
    const orgs=await read('https://claude.ai/api/organizations');
    if(!Array.isArray(orgs))return;
    const active=document.cookie.match(/(?:^|;\s*)lastActiveOrg=([^;]*)/)?.[1];
    const org=orgs.length===1?orgs[0]:orgs.find(o=>o.uuid===active);
    if(!org && orgs.length>1)throw 409;
    if(!org || !/^[\da-f]{8}-(?:[\da-f]{4}-){3}[\da-f]{12}$/i.test(org.uuid))return;
    const usage=await read('https://claude.ai/api/organizations/'+org.uuid+'/usage');
    for(const [period,kind,minutes] of [['five_hour','session',300],['seven_day','weekly_all',10080]]){
        for(const pool of [usage[period], usage.limits?.find(p=>p.kind===kind)]){
            if(!pool)continue;
            const prior=rows.length;
            add(minutes,pool.utilization??pool.percent,pool.resets_at);
            if(rows.length>prior)break;
        }
    }
 }
 [cursor,gemini,qwen,claude][source-3]().then(()=>{
    if(rows.length)window.__driftReading=JSON.stringify(rows.sort((a,b)=>(a[0]<0?1e6:a[0])-(b[0]<0?1e6:b[0])));
    else if(!interactive)window.__driftReading='[-204]';
 }).catch(status=>{
    const code=[401,403,409,429].includes(status)?status:502;
    if(!interactive)window.__driftReading=JSON.stringify([-code]);
 }).finally(()=>setTimeout(()=>window.__driftBusy=false,12000));
 return '';
})())JS"
