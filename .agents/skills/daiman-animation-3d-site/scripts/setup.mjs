// Run from a new site directory, never from the installed skill directory.
import fs from 'node:fs'
import path from 'node:path'
import os from 'node:os'
import {spawnSync} from 'node:child_process'

const args = new Set(process.argv.slice(2))
const cwd = process.cwd()
const win = process.platform === 'win32'
const cache = path.join(cwd, '.daiman')
const env = {...process.env, npm_config_cache:path.join(cache,'npm'), npm_config_fetch_retries:'1',
  npm_config_fetch_timeout:'30000', npm_config_maxsockets:'4', npm_config_update_notifier:'false', npm_config_fund:'false'}
const exists = fs.existsSync
const fail = message => { throw Error(message) }
function run(cmd, params, probe=false, customEnv=env) {
  const result = spawnSync(cmd, params, {
    env:customEnv, stdio:probe?'pipe':'inherit', encoding:'utf8',
    timeout:probe?10000:cmd==='npm'?180000:600000, shell:win && cmd==='npm'
  })
  if (probe) return result.status===0 ? result.stdout.trim().split('\n')[0] : null
  if (result.status!==0) fail('Не выполнено '+path.basename(cmd)+' '+params.join(' ')+
    '. Проверь сеть, права и свободное место. Затем повтори эту же команду.')
}
function protect(name) {
  if(fs.lstatSync(name,{throwIfNoEntry:false})?.isSymbolicLink())fail('Проверь символическую ссылку '+name)
}
function main() {
  const flags=['--init','--three','--gsap']
  if(args.has('--help'))return console.log('node setup.mjs '+flags.join(' ')+'\nБез параметров выполняется только диагностика.')
  for(const flag of args)if(!flags.includes(flag))fail('Неизвестный параметр '+flag)
  for(const p of ['.daiman','.daiman/npm'])protect(p)
  const npm=run('npm',['--version'],true)
  const summary={node:process.version,npm,os:process.platform,arch:process.arch,project:cwd}
  console.log(JSON.stringify(summary,null,2))
  if(!args.size)return
  if(cwd===os.homedir()||cwd===path.parse(cwd).root)fail('Перейди в отдельную папку сайта.')
  if(!npm)fail('Не найден npm. Проверь локальный Node и PATH.')
  const [major,minor]=process.versions.node.split('.').map(Number)
  if(major<22 || major===22 && minor<12)fail('Выбери Node LTS от 22.12, например локальный Node 24.')
  for(const p of ['package.json','package-lock.json','node_modules','.gitignore'])protect(p)
  if(!exists('package.json')){
    if(!args.has('--init'))fail('Для создания нового сайта добавь --init в пустой папке.')
    if(fs.readdirSync('.').some(f=>!['.DS_Store','.daiman'].includes(f)))fail('Папка занята. Создай пустую подпапку для сайта.')
    const pkg={name:'daiman-web',private:true,type:'module',daiman:{schema:1},
      scripts:{dev:'vite',build:'vite build',preview:'vite preview'}}
    fs.writeFileSync('package.json',JSON.stringify(pkg,null,2)+'\n',{flag:'wx'})
  }
  const pkg=JSON.parse(fs.readFileSync('package.json','utf8'))
  if(pkg.daiman?.schema!==1||pkg.name!=='daiman-web'||pkg.private!==true||pkg.scripts?.build!=='vite build')
    fail('Это существующий проект. Сохрани его файлы и используй действующий менеджер пакетов.')
  if(!exists('.gitignore'))fs.writeFileSync('.gitignore','node_modules/\ndist/\n.daiman/\n.env*\n',{flag:'wx'})
  const prod=['three','gsap'].filter(k=>args.has('--'+k))
  const dev=['vite']
  const existing={...pkg.dependencies,...pkg.devDependencies}
  const missing=Object.keys(existing).some(k=>!exists(path.join('node_modules',k,'package.json')))
  if(missing||Object.keys(existing).length&&!exists('package-lock.json'))run('npm',['install','--include=dev'])
  for(const [flag,list] of [['--save-prod',prod],['--save-dev',dev]]){
    const names=list.filter(n=>!existing[n])
    if(names.length) run('npm',['install','--include=dev','--save-exact',flag,...names])
  }
  for(const n of [...prod,...dev])if(!exists(path.join('node_modules',n,'package.json')))
    fail('Не найден '+n+' в node_modules. Проверь локальную установку.')
  console.log('Окружение готово. Можно начать с одного элемента страницы.')
}
try{main()}catch(e){console.error(e.message);process.exitCode=1}
