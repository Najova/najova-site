// Copyright (c) 2026 MENZEEKO. Licensed under the Apache License 2.0 (see LICENSE).
// Types into the container as a host's Console does: node test-console.mjs <image> <name> <port> [pipe] (Docker Desktop on Windows).
import http from 'node:http';import {execFileSync} from 'node:child_process';
const d=(...a)=>execFileSync('docker',a,{encoding:'utf8',stdio:['ignore','pipe','pipe']}).trim(), wait=(ms)=>new Promise(r=>setTimeout(r,ms));
const quiet=(...a)=>{try{return d(...a)}catch(e){return 'ERR '+(e.stderr||e.message).slice(0,200)}};
const attach=(name)=>new Promise((ok,no)=>{const r=http.request({socketPath:'//./pipe/dockerDesktopLinuxEngine',method:'POST',path:`/containers/${name}/attach?stream=1&stdin=1&stdout=1`,headers:{Upgrade:'tcp',Connection:'Upgrade'}});r.on('upgrade',(res,s)=>{const o={s,out:''};s.on('data',b=>o.out+=b);s.on('error',()=>{});ok(o)});r.on('error',no);r.end()});
const until=async(f,ms)=>{const t=Date.now();while(Date.now()-t<ms){if(await f())return true;await wait(500)}return false};
const [img,name,port,tty]=[process.argv[2],process.argv[3],process.argv[4],process.argv[5]!=='pipe'];
let bad=0;const check=(w,ok,x='')=>{if(!ok)bad++;console.log(`${name} ${ok?'ok  ':'FAIL'} ${w} ${ok?'':x}`)};
const vol=name+'-data';
const run=()=>d('run','-d',tty?'-it':'-i','--name',name,'--memory','256m','--cpus','0.5','-p',`127.0.0.1:${port}:8080`,'-e','NAJOVA_PANEL_PASSWORD=test-password-1','-e','NAJOVA_PROJECT_GIT=https://github.com/najova/no-such-repository-here','-v',`${vol}:/home/container`,img);
const get=async(p='/',h={})=>{try{const r=await fetch(`http://127.0.0.1:${port}${p}`,{headers:h});return [r.status,await r.text()]}catch{return [0,'']}};
try{
run();
const ready=await until(()=>quiet('logs',name).includes('Ready on port'),100000);
check('starts though Git cannot open the repository',ready,quiet('logs','--tail','6',name));
if(ready){
 const c=await attach(name);
 const type=async(t,want,ms=12000)=>{c.out='';c.s.write(t+'\r');if(!tty)c.s.write('\n');return until(()=>want.test(c.out),ms)};
 check('Console: help',await type('help',/Commands: status/),c.out);
 check('Console: status',await type('status',/Site: running since/),c.out);
 check('Console: capitals',await type('STATUS',/Site: running since/),c.out);
 check('Console: unknown word',await type('dance',/no command dance/),c.out);
 check('Console: stop',await type('stop',/Site stopped/),c.out);
 check('  the site is down',(await get())[0]===503);
 check('Console: start',await type('start',/Site started/),c.out);
 check('  the site is up',await until(async()=>(await get())[0]===200,15000));
 check('Console: restart',await type('restart',/Site started/),c.out);
 check('Console: pull (cannot be opened, does not hang)',await type('pull',/Git clone failed|No Git URL|Git pull failed/,30000),c.out);
 if(tty){c.s.write('\x04');await wait(1500);check('Console still answers after Ctrl+D',await type('status',/Site: /),c.out)}
 check('Console: update',await type('update',/Installed .*[\s\S]*Site started/,90000),c.out.slice(-400));
 c.s.destroy();await wait(800);
 const c2=await attach(name);c2.s.write(tty?'help\r':'help\n');check(tty?'Console after closing and opening it':'(pipe reopened)',await until(()=>/Commands: status/.test(c2.out),8000)||!tty,c2.out);c2.s.destroy();
 const auth={Authorization:'Basic '+Buffer.from('panel:test-password-1').toString('base64')};
 check('panel 401 without, 200 with the password',(await get('/panel/'))[0]===401&&(await get('/panel/',auth))[0]===200);
 d('exec',name,'sh','-c','printf "\\$page[Kept]\\n  \\$paragraph[my own page stays]\\n\\$endpage\\n" > /home/container/site/index.wnaj');
 const t0=Date.now();d('stop','-t','20',name);check('stops cleanly',Date.now()-t0<15000);
 d('rm',name);run();
 check('container made again: site kept',await until(async()=>(await get())[1].includes('my own page stays'),60000));
 check('  and Najova was not installed again',!quiet('logs',name).includes('Installing Najova'));
}
}catch(e){bad++;console.log(name,'FAIL',e.message.slice(0,300))}
quiet('rm','-f',name);quiet('volume','rm',vol);
console.log(name,bad?`${bad} failed`:'all passed');
