// The computers of the BookVerse library: a full desktop (taskbar, Start menu, windows, disks, Explorer,
// Settings, programs and games), shown full screen when a reader sits down in the Computer Room.
// Names, icons and wallpapers are BookVerse's own. The network is used only when the reader searches:
// Wikipedia and Wiktionary (open APIs, no key). Files stay in this browser. Nothing here can order or pay.
import { GAMES, GAMES_CSS } from './games.js?v=202612241643';
import { PDF_CSS, reader, warm } from './pdf.js?v=202612241643';
import { ICON, LINE } from './pcicons.js?v=202612241643';
import { DEFAULTS, PAGES, createFiles, createPlaces, explorer, itemButton, itemMenu, newFile, paste, photos, player, rename, settings, trash, wallCss } from './pcapps.js?v=202612241643';
const STYLE = `
#pc { --acc: #2563eb; --on: #fff; --win: #f3f5fa; --body: #fcfdff; --fg: #16181d; --sub: #5a6272; --line: #10182822; --hov: #1018280f; --in: #fff; --bar: #edf2fbf2; --fly: #f4f7fdf7; --err: #b91c1c; --acct: color-mix(in srgb, var(--acc) 85%, #000); --sel: color-mix(in srgb, var(--acc) 17%, transparent);
  position: fixed; inset: var(--pc-top, 62px) 0 var(--pc-bottom, 0px) 0; z-index: 20; display: none; flex-direction: column; background: #050914; color: var(--fg); font: 14px/1.45 "Segoe UI Variable Text", "Segoe UI", system-ui, -apple-system, Roboto, sans-serif; user-select: text; -webkit-user-select: text; touch-action: auto; opacity: 0; transition: opacity .25s; color-scheme: light; }
#pc.dark { --win: #1f2229; --body: #272b33; --fg: #f4f6fa; --sub: #b3bbca; --line: #ffffff20; --hov: #ffffff14; --in: #181b21; --bar: #1a1e29f2; --fly: #222733f7; --err: #fca5a5; --acct: color-mix(in srgb, var(--acc) 45%, #fff); --sel: color-mix(in srgb, var(--acc) 42%, transparent); color-scheme: dark; }
#pc.on { opacity: 1; } #pc * { box-sizing: border-box; } #pc svg { width: 100%; height: 100%; display: block; } #pc button { font-family: inherit; color: inherit; }
#pc .ic { display: block; width: 44px; height: 44px; flex: none; } #pc .ln { display: block; width: 18px; height: 18px; flex: none; }
#pc .desk { position: relative; z-index: 0; isolation: isolate; flex: 1; min-height: 0; overflow: hidden; background: #3b82f6 center / cover no-repeat; }
#pc .icons { position: absolute; inset: 0; padding: 10px 8px; display: grid; grid-auto-flow: column; grid-template-rows: repeat(auto-fill, 94px); grid-auto-columns: 92px; gap: 4px; justify-content: start; overflow: auto; }
#pc .icons .it { height: 94px; justify-content: flex-start; padding-top: 7px; color: #fff; text-shadow: 0 1px 3px #000c, 0 0 2px #000a; } #pc .icons .it:hover { background: #ffffff2e; } #pc .icons .it.on, #pc .icons .it:focus-visible { background: #ffffff45; outline: 1px solid #ffffffa0; }
#pc .it { display: flex; flex-direction: column; align-items: center; gap: 5px; min-width: 0; background: none; border: 0; border-radius: 6px; padding: 8px 5px; font: 400 12.5px/1.3 inherit; font-size: 12.5px; line-height: 1.3; text-align: center; cursor: default; -webkit-touch-callout: none; user-select: none; -webkit-user-select: none; }
#pc .it .nm { display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; overflow-wrap: anywhere; max-width: 100%; } #pc .it small { font-size: 11.5px; color: var(--sub); max-width: 100%; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
#pc .main .it:hover { background: var(--hov); } #pc .main .it.on { background: var(--sel); } #pc .main .it:focus-visible { outline: 2px solid var(--acc); outline-offset: -2px; }
#pc .th { width: 100%; height: 72px; object-fit: cover; border-radius: 4px; pointer-events: none; } #pc .icons .th { width: 60px; height: 44px; }
#pc .cover { width: 86px; height: 124px; border-radius: 3px 8px 8px 3px; box-shadow: inset 6px 0 0 #0003, 0 4px 12px #0005; display: flex; flex-direction: column; justify-content: space-between; padding: 11px 7px 8px 13px; overflow: hidden; color: #fff; font: 700 11px/1.25 Georgia, serif; text-align: left; background: var(--c) center / cover; }
#pc .cover span { display: -webkit-box; -webkit-line-clamp: 5; -webkit-box-orient: vertical; overflow: hidden; } #pc .cover em { font: 400 9.5px/1.2 Georgia, serif; opacity: .85; max-height: 24px; overflow: hidden; }
#pc .win { position: absolute; display: flex; flex-direction: column; background: var(--win); border: 1px solid var(--line); border-radius: 9px; box-shadow: 0 2px 8px #0003; overflow: hidden; min-width: 280px; min-height: 160px; } #pc .win.cur { box-shadow: 0 20px 56px #0007; }
#pc:not(.calm) .win { animation: pcwin .14s ease-out; } @keyframes pcwin { from { transform: scale(.95); opacity: 0; } }
#pc .win.max { inset: 0 !important; width: auto !important; height: auto !important; border-radius: 0; border: 0; }
#pc .win > header { display: flex; align-items: center; height: 36px; flex: none; padding-left: 11px; font-size: 12.5px; cursor: default; touch-action: none; user-select: none; -webkit-user-select: none; } #pc .win > header .ic { width: 17px; height: 17px; margin-right: 9px; }
#pc .win > header span { flex: 1; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; } #pc .win:not(.cur) > header { opacity: .65; }
#pc .win > header button { width: 46px; height: 100%; border: 0; background: none; display: grid; place-items: center; cursor: default; } #pc .win > header .ln { width: 17px; height: 17px; } #pc .win > header button:hover { background: var(--hov); } #pc .win > header .cl:hover { background: #d13438; color: #fff; }
#pc .grip { position: absolute; z-index: 3; touch-action: none; } #pc .win.max .grip { display: none; }
#pc .snap { position: absolute; border-radius: 9px; background: color-mix(in srgb, var(--acc) 26%, #ffffff55); border: 1px solid #ffffffb0; display: none; }
#pc .body { flex: 1; min-height: 0; overflow: auto; padding: 14px; display: flex; flex-direction: column; gap: 10px; background: var(--body); border-top: 1px solid var(--line); } #pc .body:not(.pdf):not(:has(> .game)):not(.ph) { zoom: var(--text, 1); }
#pc .row { display: flex; gap: 8px; flex-wrap: wrap; align-items: center; }
#pc input:not([type=range]), #pc textarea, #pc select { background: var(--in); color: var(--fg); border: 1px solid var(--line); border-bottom-color: var(--sub); border-radius: 5px; padding: 8px 11px; font: 14.5px inherit; font-family: inherit; min-width: 0; } #pc input:not([type=range]):focus, #pc textarea:focus { outline: none; border-bottom: 2px solid var(--acc); }
#pc input[type=range] { accent-color: var(--acc); min-width: 90px; flex: 1; } #pc input.grow { flex: 1; } #pc textarea { width: 100%; resize: none; line-height: 1.55; } #pc ::placeholder { color: var(--sub); opacity: 1; }
#pc button.b { background: var(--in); border: 1px solid var(--line); border-radius: 5px; padding: 7px 13px; font-size: 13.5px; cursor: pointer; white-space: nowrap; } #pc button.b:hover { background: color-mix(in srgb, var(--fg) 7%, var(--in)); } #pc button.b.go { background: var(--acc); color: var(--on); border-color: transparent; } #pc button.b.go:hover { background: color-mix(in srgb, var(--acc) 88%, #000); } #pc button:disabled { opacity: .38; }
#pc button:focus-visible, #pc select:focus-visible, #pc input[type=range]:focus-visible { outline: 2px solid var(--fg); outline-offset: 1px; }
#pc .list { display: flex; flex-direction: column; gap: 5px; } #pc .item { display: block; width: 100%; text-align: left; background: var(--win); border: 1px solid var(--line); border-radius: 6px; padding: 9px 13px; font-size: 14px; cursor: pointer; } #pc .item:hover, #pc .item.on { background: var(--sel); } #pc .item b { display: block; } #pc small, #pc .dim { color: var(--sub); }
#pc article { max-width: 760px; } #pc article h2 { margin: 4px 0 8px; font-size: 24px; } #pc article h3 { margin: 18px 0 4px; } #pc article p { margin: 0 0 10px; } #pc article img { float: right; max-width: 38%; border-radius: 8px; margin: 0 0 10px 16px; } #pc a { color: var(--acct); }
#pc .calc { display: grid; grid-template-columns: repeat(5, 1fr); gap: 4px; } #pc .calc button { padding: 13px 0; font-size: 16px; }
#pc .split { flex: 1; min-height: 0; display: grid; grid-template-columns: 190px 1fr; gap: 12px; } #pc .code { grid-template-columns: 1fr 1fr; } #pc .split > * { min-height: 0; } #pc .split .list { overflow: auto; } #pc iframe { width: 100%; height: 100%; border: 1px solid var(--line); border-radius: 6px; background: #fff; }
/* Explorer, Settings */
#pc .xp { padding: 0; gap: 0; overflow: hidden; } #pc .bar1, #pc .bar2 { display: flex; align-items: center; gap: 3px; padding: 6px 8px; flex: none; background: var(--win); border-bottom: 1px solid var(--line); } #pc .bar2 { overflow-x: auto; scrollbar-width: none; } #pc .bar2 u { width: 1px; height: 20px; background: var(--line); flex: none; margin: 0 5px; }
#pc .tb { display: flex; align-items: center; gap: 7px; height: 32px; min-width: 34px; justify-content: center; padding: 0 8px; border: 0; border-radius: 5px; background: none; font-size: 13px; white-space: nowrap; cursor: default; flex: none; } #pc .tb:hover:not(:disabled) { background: var(--hov); } #pc .more { display: none; }
#pc .crumbs { flex: 1; min-width: 60px; display: flex; align-items: center; gap: 2px; height: 32px; padding: 0 8px; background: var(--in); border: 1px solid var(--line); border-radius: 5px; overflow-x: auto; scrollbar-width: none; } #pc .crumbs .ic { width: 17px; height: 17px; margin-right: 4px; } #pc .crumbs button { border: 0; background: none; border-radius: 4px; padding: 3px 7px; font-size: 13px; white-space: nowrap; } #pc .crumbs button:hover { background: var(--hov); }
#pc .bar1 input { width: 190px; height: 32px; padding: 4px 10px; font-size: 13px; margin-left: 5px; } #pc .cols { flex: 1; min-height: 0; display: flex; position: relative; }
#pc .side { width: 196px; flex: none; overflow: auto; padding: 8px 6px; border-right: 1px solid var(--line); background: var(--win); } #pc .side button { display: flex; align-items: center; gap: 10px; width: 100%; height: 34px; padding: 0 10px; border: 0; border-radius: 5px; background: none; font-size: 13px; text-align: left; cursor: default; } #pc .side button:hover { background: var(--hov); } #pc .side button.on { background: var(--sel); box-shadow: inset 3px 0 0 -0px var(--acc); } #pc .side .ic { width: 19px; height: 19px; } #pc .side span { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; } #pc .side hr { border: 0; border-top: 1px solid var(--line); margin: 7px 8px; }
#pc .main { flex: 1; min-width: 0; overflow: auto; padding: 8px 10px 14px; } #pc h5 { margin: 12px 6px 6px; font-size: 13px; font-weight: 600; } #pc .items.grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(108px, 1fr)); gap: 5px; align-items: start; } #pc .items.disks { grid-template-columns: repeat(auto-fill, minmax(236px, 1fr)); }
#pc .items.grid:not(.disks) .ic { width: 58px; height: 58px; } #pc .disks .it { display: grid; grid-template-columns: 50px 1fr; column-gap: 12px; text-align: left; align-items: center; justify-items: start; padding: 10px; } #pc .disks .ic { grid-row: span 3; } #pc .meter { width: 100%; height: 13px; border: 1px solid var(--line); background: var(--in); border-radius: 3px; overflow: hidden; } #pc .meter b { display: block; height: 100%; background: var(--acc); }
#pc .items.list { display: block; } #pc .items.list .it, #pc .heads { display: grid; grid-template-columns: 22px minmax(120px, 2.2fr) minmax(90px, 1.3fr) minmax(70px, 1fr) 64px; gap: 9px; align-items: center; text-align: left; width: 100%; padding: 6px 8px; font-size: 13px; } #pc .heads { color: var(--sub); font-size: 12px; border-bottom: 1px solid var(--line); margin-bottom: 4px; } #pc .heads span:first-child { grid-column: span 2; } #pc .items.list .ic, #pc .items.list .th { width: 22px; height: 22px; } #pc .items.list .cover { width: 16px; height: 22px; padding: 0; box-shadow: none; border-radius: 2px; } #pc .items.list .cover > * { display: none; } #pc .items.list .nm { display: block; white-space: nowrap; text-overflow: ellipsis; }
#pc .foot { flex: none; height: 26px; display: flex; align-items: center; padding: 0 12px; font-size: 12px; color: var(--sub); background: var(--win); border-top: 1px solid var(--line); overflow: hidden; white-space: pre; } #pc .empty { text-align: center; margin: 40px 10px; }
#pc .set { padding: 4px 22px 24px; } #pc .set h2 { font-size: 26px; font-weight: 600; margin: 10px 0 14px; } #pc .card { display: flex; align-items: center; gap: 14px; background: var(--win); border: 1px solid var(--line); border-radius: 6px; padding: 13px 15px; margin-bottom: 4px; } #pc .card .tx { flex: 1; min-width: 0; } #pc .card b { font-weight: 500; } #pc .card small { display: block; font-size: 12.5px; }
#pc .hero { display: flex; align-items: center; gap: 16px; margin: 4px 0 14px; } #pc .hero .ic { width: 66px; height: 66px; } #pc .hero .ln { width: 44px; height: 44px; color: var(--acct); } #pc .hero b { font-size: 19px; font-weight: 600; } #pc .hero small { display: block; }
#pc .who { display: flex; align-items: center; gap: 11px; padding: 6px 8px 14px; } #pc .face { width: 38px; height: 38px; border-radius: 50%; display: grid; place-items: center; background: var(--acc); color: #fff; font: 600 17px inherit; font-size: 17px; font-style: normal; flex: none; }
#pc .sw { width: 42px; height: 22px; flex: none; border-radius: 12px; border: 1px solid var(--sub); background: none; position: relative; cursor: pointer; } #pc .sw::after { content: ''; position: absolute; left: 4px; top: 4px; width: 12px; height: 12px; border-radius: 50%; background: var(--sub); transition: left .12s; } #pc .sw[aria-checked=true] { background: var(--acc); border-color: var(--acc); } #pc .sw[aria-checked=true]::after { left: 23px; background: #fff; }
#pc .walls { display: grid; grid-template-columns: repeat(auto-fill, minmax(118px, 1fr)); gap: 8px; margin-bottom: 14px; } #pc .wall { aspect-ratio: 16 / 9; border: 2px solid var(--line); border-radius: 7px; background-size: cover; background-position: center; cursor: pointer; } #pc .wall.on { outline: 3px solid var(--acc); } #pc .dot { width: 28px; height: 28px; border-radius: 50%; border: 2px solid var(--body); cursor: pointer; } #pc .dot.on { outline: 2px solid var(--fg); }
#pc .ph { padding: 0; gap: 0; overflow: hidden; } #pc .stage { flex: 1; min-height: 0; display: grid; place-items: center; overflow: hidden; background: #14161b; outline: none; } #pc .stage img { max-width: 100%; max-height: 100%; min-height: 0; object-fit: contain; }
#pc .now { display: flex; gap: 18px; align-items: center; } #pc .now .art { width: 104px; height: 104px; } #pc .now > div { flex: 1; min-width: 0; display: grid; gap: 6px; } #pc .now b { font-size: 19px; }
/* taskbar, Start menu, flyouts */
#pc .bar { height: 48px; flex: none; display: flex; align-items: center; padding: 0 8px; background: var(--bar); border-top: 1px solid var(--line); position: relative; z-index: 6; user-select: none; -webkit-user-select: none; } #pc .bar .lft { flex: 1 1 0; } #pc.left .bar .lft { display: none; } #pc .bar .mid { display: flex; gap: 3px; overflow-x: auto; scrollbar-width: none; min-width: 0; } #pc .bar .rgt { flex: 1 1 0; display: flex; justify-content: flex-end; align-items: center; gap: 2px; }
#pc .bar .tk { position: relative; width: 42px; height: 42px; flex: none; border: 0; border-radius: 6px; background: none; display: grid; place-items: center; cursor: default; } #pc .bar .tk .ic { width: 27px; height: 27px; } #pc .bar .tk:hover, #pc .bar .tk.cur { background: color-mix(in srgb, var(--fg) 10%, transparent); } #pc .bar .tk.run::after { content: ''; position: absolute; left: 50%; bottom: 2px; width: 6px; height: 3px; margin-left: -3px; border-radius: 2px; background: var(--sub); } #pc .bar .tk.cur::after { width: 17px; margin-left: -8.5px; background: var(--acct); }
#pc .bar .tr { height: 40px; border: 0; border-radius: 6px; background: none; padding: 0 8px; display: flex; align-items: center; gap: 8px; font-size: 12px; line-height: 1.3; text-align: right; cursor: default; white-space: nowrap; } #pc .bar .tr:hover { background: color-mix(in srgb, var(--fg) 10%, transparent); } #pc .bar .off { color: var(--err); }
#pc .fly { position: absolute; bottom: 58px; z-index: 8; background: var(--fly); border: 1px solid var(--line); border-radius: 10px; box-shadow: 0 18px 50px #0006; max-width: calc(100% - 16px); max-height: calc(100% - 68px); overflow: auto; } #pc:not(.calm) .fly { animation: pcfly .16s ease-out; } @keyframes pcfly { from { transform: translateY(26px); opacity: 0; } }
#pc .start { width: 600px; left: 50%; margin-left: -300px; display: flex; flex-direction: column; padding: 22px 0 0; } #pc.left .start { left: 8px; margin-left: 0; } #pc .start > input { margin: 0 30px; border-radius: 18px !important; padding: 9px 18px !important; } #pc .start .mids { padding: 12px 26px 8px; min-height: 320px; } #pc .start .hd { display: flex; justify-content: space-between; align-items: center; margin: 8px 6px; font-weight: 600; } #pc .pins { display: grid; grid-template-columns: repeat(6, 1fr); gap: 3px; } #pc .pins button { display: flex; flex-direction: column; align-items: center; gap: 6px; border: 0; background: none; border-radius: 6px; padding: 9px 2px; font-size: 12px; cursor: default; min-width: 0; text-align: center; } #pc .pins .ic { width: 34px; height: 34px; }
#pc .rows { display: grid; grid-template-columns: 1fr 1fr; gap: 2px; } #pc .rows.one { grid-template-columns: 1fr; } #pc .rows button { display: flex; align-items: center; gap: 12px; border: 0; background: none; border-radius: 6px; padding: 8px 10px; text-align: left; font-size: 13px; min-width: 0; cursor: default; } #pc .rows .ic { width: 28px; height: 28px; } #pc .rows span { min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; } #pc .rows small { display: block; font-size: 11.5px; overflow: hidden; text-overflow: ellipsis; } #pc .pins button:hover, #pc .rows button:hover { background: var(--hov); }
#pc .start footer { position: sticky; bottom: 0; display: flex; justify-content: space-between; align-items: center; padding: 9px 34px; background: color-mix(in srgb, var(--fg) 5%, var(--fly)); border-top: 1px solid var(--line); } #pc .start footer .who { padding: 0; font-size: 13px; } #pc .start footer .face { width: 30px; height: 30px; font-size: 14px; }
#pc .quick { width: 330px; right: 8px; padding: 16px; } #pc .tiles { display: grid; grid-template-columns: repeat(3, 1fr); gap: 10px; margin-bottom: 14px; } #pc .tiles button { height: 52px; border: 1px solid var(--line); border-radius: 6px; background: var(--in); display: grid; place-items: center; cursor: pointer; } #pc .tiles button[aria-pressed=true] { background: var(--acc); color: #fff; } #pc .tiles div { text-align: center; font-size: 12px; } #pc .tiles div button { width: 100%; margin-bottom: 4px; } #pc .quick .sl { display: flex; gap: 12px; align-items: center; margin-top: 10px; }
#pc .cal { width: 318px; right: 8px; padding: 14px 16px; } #pc .cal table { width: 100%; border-collapse: collapse; text-align: center; font-size: 13px; } #pc .cal td, #pc .cal th { height: 36px; font-weight: 400; } #pc .cal th { color: var(--sub); font-size: 12px; } #pc .cal .o { color: var(--sub); opacity: .65; } #pc .cal .t { background: var(--acc); color: #fff; border-radius: 50%; }
#pc .menu { position: absolute; z-index: 12; min-width: 210px; max-width: 300px; padding: 4px; background: var(--fly); border: 1px solid var(--line); border-radius: 8px; box-shadow: 0 10px 30px #0005; } #pc .menu button { display: flex; align-items: center; gap: 12px; width: 100%; height: 34px; padding: 0 12px; border: 0; border-radius: 5px; background: none; font-size: 13px; text-align: left; cursor: default; } #pc .menu button:hover:not(:disabled), #pc .menu button:focus { background: var(--hov); outline: none; } #pc .menu hr { border: 0; border-top: 1px solid var(--line); margin: 4px 0; }
#pc .veil { position: absolute; inset: 0; z-index: 14; background: #0005; display: grid; place-items: center; } #pc .dlg { width: min(400px, 92%); background: var(--body); border: 1px solid var(--line); border-radius: 9px; box-shadow: 0 20px 60px #0008; overflow: hidden; } #pc .dlg > div { padding: 20px 22px; display: grid; gap: 12px; } #pc .dlg h3 { margin: 0; font-size: 18px; font-weight: 600; overflow-wrap: anywhere; } #pc .dlg p { margin: 0; } #pc .dlg dl { display: grid; grid-template-columns: 90px 1fr; gap: 7px 12px; margin: 0; font-size: 13px; } #pc .dlg dt { color: var(--sub); } #pc .dlg dd { margin: 0; overflow-wrap: anywhere; } #pc .dlg footer { display: flex; gap: 8px; padding: 14px 22px; background: var(--win); border-top: 1px solid var(--line); } #pc .dlg footer button { flex: 1; }
#pc .game canvas { border-color: var(--line); } #pc .toast { position: absolute; right: 14px; bottom: 62px; z-index: 13; max-width: min(340px, 90%); background: var(--fly); border: 1px solid var(--line); border-radius: 8px; padding: 12px 16px; box-shadow: 0 10px 30px #0005; display: flex; gap: 12px; align-items: center; font-size: 13.5px; } #pc .toast .ic { width: 22px; height: 22px; }
#pc .dim1, #pc .warm { position: absolute; inset: 0; z-index: 30; pointer-events: none; background: #000; opacity: 0; } #pc .warm { background: #ff8a1f; mix-blend-mode: multiply; opacity: 0; }
#pc .boot { position: absolute; inset: 0; display: grid; place-content: center; justify-items: center; gap: 46px; background: #04060e; color: #fff; z-index: 20; transition: opacity .3s; font-size: 17px; } #pc .boot .ic { width: 112px; height: 112px; } #pc .ring { width: 34px; height: 34px; border-radius: 50%; border: 3px solid #ffffff30; border-top-color: #fff; animation: pcring .9s linear infinite; } @keyframes pcring { to { transform: rotate(360deg); } }
#pc .lock { position: absolute; inset: 0; z-index: 19; background: #3b82f6 center / cover; color: #fff; display: flex; flex-direction: column; align-items: center; padding-top: 12vh; border: 0; width: 100%; text-shadow: 0 2px 14px #000a; cursor: pointer; } #pc .lock b { font-size: 84px; font-weight: 600; line-height: 1.1; } #pc .lock span { font-size: 19px; } #pc .lock em { margin-top: auto; margin-bottom: 34px; font-style: normal; }
@media (max-width: 700px) { #pc .icons { grid-auto-flow: row; grid-template-rows: none; grid-template-columns: repeat(auto-fill, minmax(84px, 1fr)); grid-auto-rows: 96px; grid-auto-columns: auto; justify-content: stretch; } #pc .bar .lft, #pc .bar .pin, #pc .bar .stat { display: none; } #pc .bar .mid { flex: 1; } #pc .bar .rgt { flex: none; } #pc .bar1 input { width: 104px; } #pc .more { display: flex; } #pc .xp:not(.st) .side { position: absolute; inset: 0 auto 0 0; width: 220px; z-index: 4; display: none; box-shadow: 8px 0 30px #0005; } #pc .xp.open .side { display: block; } #pc .st .side { width: 54px; padding: 8px 4px; } #pc .st .side span, #pc .st .who b { display: none; } #pc .st .who { padding: 2px 4px 10px; } #pc .set { padding: 4px 12px 20px; } #pc .card { flex-wrap: wrap; } #pc .pins { grid-template-columns: repeat(4, 1fr); } #pc .rows { grid-template-columns: 1fr; } #pc .start { left: 8px !important; right: 8px; width: auto; margin: 0 !important; } #pc .start > input { margin: 0 18px; } #pc .start .mids { padding: 8px 12px; } #pc .start footer { padding: 9px 18px; } #pc .items.list .it, #pc .heads { grid-template-columns: 22px 1fr 60px; } #pc .items.list .it small:nth-of-type(1), #pc .items.list .it small:nth-of-type(2), #pc .heads span:nth-child(2), #pc .heads span:nth-child(3) { display: none; } #pc .split, #pc .code { grid-template-columns: 1fr; grid-template-rows: 120px 1fr; } #pc .code { grid-template-rows: 1fr 1fr; } #pc article img { float: none; max-width: 100%; margin: 0 0 10px; } #pc .lock b { font-size: 62px; } }
${GAMES_CSS}
${PDF_CSS}
@media (prefers-reduced-motion: reduce) { #pc, #pc .boot { transition: none; } #pc .win, #pc .fly { animation: none !important; } }`;

const h = (tag, props = {}, ...kids) => {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(props)) { if (k === 'style') e.style.cssText = v; else if (k in e) e[k] = v; else e.setAttribute(k, v); }
  e.append(...kids.filter((x) => x !== null && x !== undefined)); return e;
};
const load = (k, d) => { try { return JSON.parse(localStorage.getItem(k)) ?? d; } catch (_) { return d; } };
const save = (k, v) => { try { localStorage.setItem(k, JSON.stringify(v)); return true; } catch (_) { return false; } };
const plain = (html) => new DOMParser().parseFromString(String(html), 'text/html').body.textContent.trim(); // markup from outside is never put into the page

/** Arrow keys move to the nearest button in that direction, whatever the layout; Enter presses it. */
function arrows(root, sel) {
  root.addEventListener('keydown', (e) => {
    const d = { ArrowRight: [1, 0], ArrowLeft: [-1, 0], ArrowDown: [0, 1], ArrowUp: [0, -1] }[e.key], a = document.activeElement; if (!d || !a || !a.matches(sel)) return;
    const mid = (x) => { const r = x.getBoundingClientRect(); return [r.x + r.width / 2, r.y + r.height / 2]; }, [x, y] = mid(a); let b = null, bs = 1e9;
    for (const k of root.querySelectorAll(sel)) { if (k === a) continue; const [u, v] = mid(k), along = (u - x) * d[0] + (v - y) * d[1], off = Math.abs((u - x) * d[1]) + Math.abs((v - y) * d[0]); if (along < 12) continue; const s = along + off * 3; if (s < bs) { bs = s; b = k; } }
    e.preventDefault(); if (b) { b.focus(); b.scrollIntoView({ block: 'nearest' }); }
  });
}

/** Calculator: + - * / ^ % ! ( ) and functions, worked out by a small parser (no eval). */
export function calculate(text, deg = true) {
  const src = text.toLowerCase().replace(/×/g, '*').replace(/÷/g, '/').replace(/−/g, '-').replace(/π/g, 'pi').replace(/√/g, 'sqrt').replace(/,/g, '');
  const T = src.match(/\d*\.?\d+(?:e[+-]?\d+)?|[a-z]+|[-+*/^%!()]/g) || [];
  if (T.join('') !== src.replace(/\s+/g, '')) throw new Error('I do not know that sign');
  let i = 0; const a = deg ? Math.PI / 180 : 1;
  const F = { sin: (x) => Math.sin(x * a), cos: (x) => Math.cos(x * a), tan: (x) => Math.tan(x * a), asin: (x) => Math.asin(x) / a, acos: (x) => Math.acos(x) / a, atan: (x) => Math.atan(x) / a, sqrt: Math.sqrt, ln: Math.log, log: Math.log10, abs: Math.abs, exp: Math.exp, round: Math.round };
  const sum = () => { let v = product(); while (T[i] === '+' || T[i] === '-') v = T[i++] === '+' ? v + product() : v - product(); return v; };
  const product = () => { let v = sign(); for (;;) { if (T[i] === '*') { i++; v *= sign(); } else if (T[i] === '/') { i++; v /= sign(); } else if (T[i] !== undefined && /^[\d.a-z(]/.test(T[i])) v *= power(); else return v; } };
  const sign = () => (T[i] === '-' ? (i++, -sign()) : T[i] === '+' ? (i++, sign()) : power());
  const power = () => { const v = after(); if (T[i] === '^') { i++; return v ** sign(); } return v; };
  const after = () => { let v = atom(); for (;;) { if (T[i] === '!') { i++; if (v < 0 || v > 170 || v % 1) throw new Error('! needs a whole number up to 170'); let r = 1; for (let k = 2; k <= v; k++) r *= k; v = r; } else if (T[i] === '%') { i++; v /= 100; } else return v; } };
  const atom = () => {
    const t = T[i++]; if (t === undefined) throw new Error('Something is missing at the end');
    if (t === '(') { const v = sum(); if (T[i] === ')') i++; else if (T[i] !== undefined) throw new Error('A bracket is missing'); return v; }
    if (/^[\d.]/.test(t)) return parseFloat(t);
    if (t === 'pi') return Math.PI; if (t === 'e') return Math.E;
    if (F[t]) return F[t](atom());
    throw new Error(`I do not know "${t}"`);
  };
  const v = sum(); if (i < T.length) throw new Error('Please check the brackets');
  if (!Number.isFinite(v)) throw new Error('No result (division by zero?)');
  return +v.toPrecision(12);
}

export function createPc({ post, onOpen, onClose, inApp }) {
  let root = null, desk, icons, mid, clockEl, netEl, snap, dim, warmEl, z = 1, seq = 0, fly = null, menuEl = null, dlg = null, lockEl = null, desktopSel = null;
  const wins = new Map(), hostSubs = new Set(), setSubs = new Set(), host = { books: null }, files = createFiles(load), S = { ...DEFAULTS, ...load('bv_pc_set', {}) };
  const small = () => innerWidth < 700, go = (path) => post({ type: 'pcGo', path }), I = (n) => h('i', { className: 'ln', innerHTML: LINE[n] }), Ic = (n) => h('i', { className: 'ic', innerHTML: ICON[n] });
  const clock = () => new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', ...(S.secs ? { second: '2-digit' } : {}), hour12: !S.h24 });
  const kit = {
    h, load, save, inApp, go, arrows, host, files, S, clip: null, touch: matchMedia('(pointer: coarse)').matches, clock, user: () => host.user || 'Reader', apps: () => APPS.filter((a) => !a.hidden && (!a.when || a.when())),
    onHost: (f) => { hostSubs.add(f); return () => hostSubs.delete(f); }, onSet: (f) => { setSubs.add(f); return () => setSubs.delete(f); },
    set(x) { Object.assign(S, x); save('bv_pc_set', S); apply(); setSubs.forEach((f) => f()); }, open: (id, arg) => open(APPS.find((a) => a.id === id), arg), openBook: (b) => openBook(b), menu, ask, toast,
    keepBook(b) { if (files.list('downloads').some((r) => r.book && r.book.i === b.i)) return toast('This book is already in Downloads'); const { i, t, a, s, f } = b; files.add({ parent: 'downloads', kind: 'pdf', name: `${t.replace(/[\\/:*?"<>|]/g, '').slice(0, 70).trim()}.pdf`, book: { i, t, a, s, f } }); toast('Saved in Downloads'); },
    keepPicture(blob) { const r = files.add({ parent: 'pictures', kind: 'img', name: 'My picture.png', blob }); toast(`"${r.name}" is in Pictures`); },
  };
  const places = kit.places = createPlaces(kit);
  const seen = (x) => { const l = load('bv_pc_recent', []).filter((y) => (x.b ? !y.b || y.b.i !== x.b.i : y.f !== x.f)); save('bv_pc_recent', [{ ...x, d: Date.now() }, ...l].slice(0, 8)); };

  function build() {
    document.head.append(h('style', { textContent: STYLE }));
    icons = h('div', { className: 'icons' }); snap = h('div', { className: 'snap' }); desk = h('div', { className: 'desk' }, icons, snap); mid = h('div', { className: 'mid', role: 'toolbar', 'aria-label': 'Taskbar' });
    clockEl = h('button', { className: 'tr', title: 'Calendar', onclick: () => toggle('cal') }); netEl = h('button', { className: 'tr stat', title: 'Quick settings', 'aria-label': 'Quick settings', onclick: () => toggle('quick') }); dim = h('div', { className: 'dim1' }); warmEl = h('div', { className: 'warm' });
    root = h('div', { id: 'pc', role: 'dialog', 'aria-label': 'Library computer' }, desk, h('div', { className: 'bar' }, h('div', { className: 'lft' }), mid, h('div', { className: 'rgt' }, netEl, clockEl, h('button', { className: 'tr off', title: 'Shut down (leave the computer)', 'aria-label': 'Shut down', onclick: () => shutDown() }, I('power')))), dim, warmEl);
    document.body.append(root); apply(); setInterval(tick, 1000); for (const t of ['online', 'offline']) addEventListener(t, tray); tray(); drawIcons(); taskbar(); files.on(drawIcons); files.ready.then(apply); arrows(icons, '.it'); arrows(mid, '.tk');
    icons.addEventListener('click', (e) => { if (!e.target.closest('.it')) { desktopSel = null; icons.querySelectorAll('.on').forEach((x) => x.classList.remove('on')); } });
    icons.oncontextmenu = (e) => { e.preventDefault(); menu(e.clientX, e.clientY, [{ icon: 'store', text: 'New folder', run: () => newFile('folder', 'desktop', kit) }, { icon: 'list', text: 'New text document', run: () => newFile('txt', 'desktop', kit) }, { icon: 'paste', text: 'Paste', off: !kit.clip || !files.get(kit.clip.id), run: () => paste('desktop', kit) }, '-', { icon: 'refresh', text: 'Refresh', run: drawIcons }, { icon: 'sys', text: 'Display settings', run: () => kit.open('settings', 'system') }, { icon: 'brush', text: 'Personalise', run: () => kit.open('settings', 'look') }]); };
    icons.addEventListener('keydown', (e) => { const r = desktopSel && desktopSel.rec; if (r && e.key === 'F2') { e.preventDefault(); rename(desktopSel, kit); } else if (r && e.key === 'Delete') { e.preventDefault(); trash(desktopSel, kit); } });
    for (const t of ['keydown', 'keyup']) root.addEventListener(t, (e) => { e.stopPropagation(); if (t !== 'keydown') return; if (lockEl) { e.preventDefault(); if (!/^(Control|Shift|Alt|Meta)$/.test(e.key)) unlock(); return; } if (e.key === 'Escape') { e.preventDefault(); esc(); } else if (e.key === ' ' && e.ctrlKey) { e.preventDefault(); toggle('start'); } });
    for (const t of ['pointerdown', 'pointermove', 'pointerup']) root.addEventListener(t, (e) => e.stopPropagation());
    root.addEventListener('pointerdown', (e) => { if (menuEl && !menuEl.contains(e.target)) shutMenu(); if (fly && !fly.el.contains(e.target) && !e.target.closest('.bar') && !e.target.closest('.menu')) shutFly(); }, true);
    root.addEventListener('contextmenu', (e) => { if (!/^(INPUT|TEXTAREA)$/.test(e.target.tagName)) e.preventDefault(); });
    new ResizeObserver(() => { for (const w of wins.values()) if (!w.el.classList.contains('max')) { w.el.style.left = `${Math.max(0, Math.min(w.el.offsetLeft, desk.clientWidth - 120))}px`; w.el.style.top = `${Math.max(0, Math.min(w.el.offsetTop, desk.clientHeight - 60))}px`; } }).observe(desk);
  }
  /** Puts the settings on the screen. */
  function apply() {
    if (!root) return; root.classList.toggle('dark', S.mode === 'dark'); root.classList.toggle('left', S.align === 'left'); root.classList.toggle('calm', S.calm); root.style.setProperty('--acc', S.acc); root.style.setProperty('--text', S.text / 100);
    const css = wallCss(S.wall, files); if (apply.wall !== css) { apply.wall = css; desk.style.backgroundImage = css; } dim.style.opacity = (100 - S.bright) / 100; warmEl.style.opacity = S.night ? .3 : 0; tick(); tray();
  }
  function tick() { if (!clockEl) return; const t = `${clock()}\n${new Date().toLocaleDateString([], { day: 'numeric', month: 'short', year: 'numeric' })}`; if (clockEl.dataset.t !== t) { clockEl.dataset.t = t; const [a, b] = t.split('\n'); clockEl.replaceChildren(h('span', {}, a, h('br'), b)); if (lockEl) lockEl.firstChild.textContent = clock(); } }
  function tray() { if (netEl) netEl.replaceChildren(I(navigator.onLine ? 'wifi' : 'off'), I(S.vol ? 'vol' : 'mute')); }
  const DESK = ['pc', 'bin', 'd', 'downloads', 'pictures', 'documents', 'music'];
  function drawIcons() {
    const had = icons.contains(document.activeElement) && document.activeElement.dataset.k; desktopSel = null;
    const app = (id) => places.app(APPS.find((a) => a.id === id)), its = [...DESK.slice(0, 6).map((l) => places.go(l, l === 'd' ? { name: 'Books', icon: 'folderbooks' } : {})), app('settings'), ...['books', 'wiki', 'dict', 'ai', 'notes', 'calc', 'code'].map(app), ...(inApp ? [] : [app('web')]), app('mine'), app('player'), places.go('games', { name: 'Games' }), ...kit.apps().filter((a) => a.game).map(places.app), ...places.list('desktop')];
    const openIt = (it) => { if (it.loc) return open(APPS[0], it.loc); if (it.img) return kit.open('photos', { key: it.key, list: places.list('desktop').filter((x) => x.img) }); it.run(); };
    icons.replaceChildren(...its.map((it) => { const e = itemButton(it, kit, { onOpen: openIt, onPick: (x, b) => { desktopSel = x; icons.querySelectorAll('.on').forEach((y) => y !== b && y.classList.remove('on')); b.classList.add('on'); }, onMenu: (x, a, b) => menu(a, b, itemMenu(x, kit, openIt)) }); if (it.key.startsWith('a:')) e.dataset.app = it.key.slice(2); return e; }));
    if (had) icons.querySelector(`[data-k="${CSS.escape(had)}"]`)?.focus();
  }

  // ------------------------------------------------------------------ taskbar
  function taskbar() {
    const top = topWin(), left = new Set(wins.values()), kids = [h('button', { className: 'tk', title: 'Start (Ctrl+Space)', 'aria-label': 'Start', 'data-t': 'start', onclick: () => toggle('start') }, Ic('logo')), h('button', { className: 'tk pin', title: 'Search', 'aria-label': 'Search', onclick: () => toggle('start', true) }, I('search'))];
    const tk = (icon, name, w, f) => { const e = h('button', { className: `tk${w ? ' run' : ' pin'}${w && w === top ? ' cur' : ''}`, title: name, 'aria-label': w ? `${name}, open` : name, onclick: f || (() => { shutFly(); if (w === topWin()) hide(w); else front(w); }) }, Ic(icon)); if (w) e.oncontextmenu = (x) => { x.preventDefault(); x.stopPropagation(); menu(x.clientX, x.clientY, [{ icon: 'max', text: 'Show', run: () => front(w) }, { icon: 'x', text: 'Close window', run: w.close }]); }; return e; };
    const pins = [['files', (w) => w.app.id === 'files' && !/^d(:|$)/.test(w.loc), () => open(APPS[0], 'home'), 'Explorer', 'explorer'], ['d', (w) => w.app.id === 'files' && /^d(:|$)/.test(w.loc), () => open(APPS[0], 'd'), 'Books', 'folderbooks'], ...['books', 'wiki', 'notes', 'g-paint', 'settings'].map((id) => { const a = APPS.find((x) => x.id === id); return [id, (w) => w.app === a, () => open(a), a.name, a.icon]; })];
    for (const [, is, run, name, icon] of pins) { const w = [...left].find(is); if (w) left.delete(w); kids.push(tk(icon, w ? w.name : name, w, w ? null : () => { shutFly(); run(); })); }
    for (const w of left) kids.push(tk(w.icon, w.name, w)); mid.replaceChildren(...kids);
  }

  // ------------------------------------------------------------------ Start menu, quick settings, calendar
  function shutFly() { if (fly) { fly.el.remove(); fly = null; } }
  function toggle(kind, find) { if (fly && fly.kind === kind) { shutFly(); focus(); return; } shutFly(); const el = { start, quick, cal }[kind](); fly = { kind, el }; root.append(el); (el.querySelector(find || (kind === 'start' && !kit.touch) ? 'input' : 'button') || el).focus(); }
  const run = (it) => { shutFly(); if (it.loc) open(APPS[0], it.loc); else if (it.img) kit.open('photos', { key: it.key, list: [it] }); else it.run(); };
  function start() {
    const q = h('input', { type: 'search', placeholder: 'Search programs, files, settings and books', 'aria-label': 'Search' }), mids = h('div', { className: 'mids' }), pin = (it) => h('button', { title: it.name, onclick: () => run(it) }, Ic(it.icon), it.name), row = (it, sub) => h('button', { onclick: () => run(it) }, Ic(it.icon), h('span', {}, it.name, h('small', { textContent: sub })));
    let all = false; const apps = kit.apps().map(places.app), ago = (t) => { const m = Math.round((Date.now() - t) / 60000); return m < 1 ? 'Just now' : m < 60 ? `${m} min ago` : m < 1440 ? `${Math.round(m / 60)} h ago` : new Date(t).toLocaleDateString(); };
    const draw = () => {
      const t = q.value.trim().toLowerCase();
      if (t) { const pg = PAGES.filter((p) => `${p[1]} ${p[3]}`.toLowerCase().includes(t)).map((p) => ({ name: p[1], icon: 'settings', sub: 'Settings', run: () => kit.open('settings', p[0]) })), hit = [...pg, ...places.find('home', t)].sort((a, b) => b.name.toLowerCase().startsWith(t) - a.name.toLowerCase().startsWith(t)).slice(0, 14); mids.replaceChildren(h('div', { className: 'hd' }, hit.length ? 'Best matches' : `Nothing found for "${q.value.trim()}"`), h('div', { className: 'rows one' }, ...hit.map((x) => row(x, x.sub || { app: 'Program', pdf: 'Book', folder: 'Folder', txt: 'Text document', img: 'Picture' }[x.kind] || '')))); return; }
      const rec = places.recent().slice(0, 6), more = h('button', { className: 'b', textContent: all ? '‹ Back' : 'All programs ›', onclick: () => { all = !all; draw(); mids.querySelector('button').focus(); } });
      if (all) { mids.replaceChildren(h('div', { className: 'hd' }, 'All programs', more), h('div', { className: 'rows' }, ...apps.slice().sort((a, b) => a.name.localeCompare(b.name)).map((x) => row(x, '')))); return; }
      mids.replaceChildren(h('div', { className: 'hd' }, 'Pinned', more), h('div', { className: 'pins' }, ...[places.go('pc'), places.go('d', { name: 'Books', icon: 'folderbooks' }), ...apps.filter((x) => !['a:files', 'a:photos'].includes(x.key))].slice(0, small() ? 16 : 18).map(pin)), h('div', { className: 'hd' }, 'Recommended'), rec.length ? h('div', { className: 'rows' }, ...rec.map((x) => row(x, ago(x.date)))) : h('p', { className: 'dim', textContent: 'The books and files you open appear here.', style: 'margin:4px 6px 14px' }));
    };
    q.oninput = draw; q.onkeydown = (e) => { if (e.key === 'Enter') { e.preventDefault(); if (q.value.trim()) mids.querySelector('.rows button')?.click(); } else if (e.key === 'ArrowDown') { e.preventDefault(); mids.querySelector('.rows button, .pins button')?.focus(); } }; draw(); arrows(mids, 'button');
    const pw = h('button', { className: 'tb', title: 'Power', 'aria-label': 'Power', onclick: () => { const r = pw.getBoundingClientRect(); menu(r.left - 150, r.top - 112, [{ icon: 'lock', text: 'Lock', run: lock }, { icon: 'refresh', text: 'Restart', run: () => shutDown(true) }, { icon: 'power', text: 'Shut down', run: () => shutDown() }]); } }, I('power'));
    return h('div', { className: 'fly start', role: 'dialog', 'aria-label': 'Start' }, q, mids, h('footer', {}, h('div', { className: 'who' }, h('i', { className: 'face', textContent: kit.user()[0].toUpperCase() }), kit.user()), pw));
  }
  function quick() {
    const tile = (icon, name, on, f) => { const b = h('button', { 'aria-label': name, onclick: () => { f(); b.setAttribute('aria-pressed', on()); } }, I(icon)); b.setAttribute('aria-pressed', on()); return h('div', {}, b, name); }, sl = (icon, k, min, name) => { const e = h('input', { type: 'range', 'aria-label': name }); Object.assign(e, { min, max: 100 }); e.value = S[k]; e.oninput = () => kit.set({ [k]: +e.value }); return h('div', { className: 'sl' }, I(icon), e); };
    const el = h('div', { className: 'fly quick', role: 'dialog', 'aria-label': 'Quick settings' }, h('div', { className: 'tiles' }, tile(navigator.onLine ? 'wifi' : 'off', navigator.onLine ? 'Connected' : 'No internet', () => navigator.onLine, () => { shutFly(); kit.open('settings', 'net'); }), tile('eye', 'Night light', () => S.night, () => kit.set({ night: !S.night })), tile('moon', 'Dark mode', () => S.mode === 'dark', () => kit.set({ mode: S.mode === 'dark' ? 'light' : 'dark' })), tile('acc', 'Large text', () => S.text > 110, () => kit.set({ text: S.text > 110 ? 100 : 130 })), tile('open', 'One click', () => S.single, () => kit.set({ single: !S.single })), tile('lock', 'Lock', () => false, () => { shutFly(); lock(); })), sl('sun', 'bright', 40, 'Brightness'), sl('vol', 'vol', 0, 'Volume'));
    const foot = h('div', { className: 'row', style: 'justify-content:space-between;margin-top:14px' }, h('small'), h('button', { className: 'b', textContent: 'All settings', onclick: () => { shutFly(); kit.open('settings'); } })); el.append(foot);
    if (navigator.getBattery) navigator.getBattery().then((b) => foot.firstChild.replaceChildren(h('span', { className: 'row' }, I('bat'), `${Math.round(b.level * 100)}%${b.charging ? ', charging' : ''}`))).catch(() => {}); return el;
  }
  function cal() {
    const now = new Date(); let y = now.getFullYear(), m = now.getMonth(); const el = h('div', { className: 'fly cal', role: 'dialog', 'aria-label': 'Calendar' });
    const draw = (d = 0) => {
      m += d; y += Math.floor(m / 12); m = (m + 12) % 12; const first = new Date(y, m, 1), back = (first.getDay() + 6) % 7, rows = []; for (let r = 0; r < 6; r++) rows.push(h('tr', {}, ...Array.from({ length: 7 }, (_, c) => { const x = new Date(y, m, 1 - back + r * 7 + c); return h('td', { className: x.toDateString() === now.toDateString() ? 't' : x.getMonth() !== m ? 'o' : '', textContent: x.getDate() }); })));
      const nav = (t, l, k) => h('button', { className: 'tb', 'aria-label': l, title: l, onclick: () => { draw(k); el.querySelectorAll('.tb')[k < 0 ? 0 : 1].focus(); } }, I(t));
      el.replaceChildren(h('b', { textContent: now.toLocaleDateString([], { weekday: 'long', day: 'numeric', month: 'long' }) }), h('div', { className: 'row', style: 'justify-content:space-between;margin:10px 0 4px' }, h('span', { textContent: first.toLocaleDateString([], { month: 'long', year: 'numeric' }) }), h('span', { style: 'display:flex' }, nav('back', 'Month before', -1), nav('next', 'Month after', 1))), h('table', {}, h('tr', {}, ...Array.from({ length: 7 }, (_, i) => h('th', { textContent: new Date(2024, 0, 1 + i).toLocaleDateString([], { weekday: 'short' }).slice(0, 3) }))), ...rows));
    }; draw(); return el;
  }

  // ------------------------------------------------------------------ menus, questions, messages, power
  function shutMenu() { if (menuEl) { const b = menuEl.back; menuEl.remove(); menuEl = null; if (b && b.isConnected) b.focus({ preventScroll: true }); } }
  function menu(x, y, l) {
    shutMenu(); const o = root.getBoundingClientRect(); menuEl = h('div', { className: 'menu', role: 'menu' }, ...l.filter(Boolean).map((e) => (e === '-' ? h('hr') : h('button', { role: 'menuitem', disabled: !!e.off, onclick: () => { shutMenu(); e.run(); } }, I(e.icon), e.text)))); menuEl.back = document.activeElement; root.append(menuEl);
    menuEl.style.left = `${Math.max(6, Math.min(x - o.left, o.width - menuEl.offsetWidth - 6))}px`; menuEl.style.top = `${Math.max(6, Math.min(y - o.top, o.height - menuEl.offsetHeight - 6))}px`; arrows(menuEl, 'button:not(:disabled)'); menuEl.querySelector('button:not(:disabled)')?.focus({ preventScroll: true });
  }
  function ask({ title, text, input, rows, ok = 'OK', only }) {
    if (dlg) dlg.end(null); const last = document.activeElement;
    return new Promise((done) => {
      const inp = input !== undefined ? h('input', { value: input, 'aria-label': title, maxLength: 80 }) : null, end = (v) => { if (!dlg) return; dlg.el.remove(); dlg = null; if (last && last.isConnected) last.focus({ preventScroll: true }); done(v); }, yes = h('button', { className: 'b go', textContent: ok, onclick: () => end(inp ? inp.value : true) });
      const el = h('div', { className: 'veil' }, h('div', { className: 'dlg', role: 'alertdialog', 'aria-label': title }, h('div', {}, h('h3', { textContent: title }), text ? h('p', { textContent: text }) : null, inp, rows ? h('dl', {}, ...rows.flatMap(([a, b]) => [h('dt', { textContent: a }), h('dd', { textContent: b })])) : null), h('footer', {}, yes, only ? null : h('button', { className: 'b', textContent: 'Cancel', onclick: () => end(null) }))));
      if (inp) inp.onkeydown = (e) => { if (e.key === 'Enter') { e.preventDefault(); yes.click(); } }; dlg = { el, end }; root.append(el); if (inp) { inp.focus(); inp.select(); } else yes.focus();
    });
  }
  let toastT = 0; function toast(t) { root.querySelector('.toast')?.remove(); const e = h('div', { className: 'toast', role: 'status' }, Ic('logo'), t); root.append(e); clearTimeout(toastT); toastT = setTimeout(() => e.remove(), 3200); }
  function lock() { shutFly(); if (lockEl) return; lockEl = h('button', { className: 'lock', 'aria-label': 'Unlock the computer', style: `background-image:${wallCss(S.wall, files).replace(/"/g, "'")}`, onclick: unlock }, h('b', { textContent: clock() }), h('span', { textContent: new Date().toLocaleDateString([], { weekday: 'long', day: 'numeric', month: 'long' }) }), h('em', { textContent: `${kit.user()} · click or press a key` })); lockEl.style.backgroundImage = wallCss(S.wall, files); root.append(lockEl); lockEl.focus(); }
  function unlock() { if (lockEl) { lockEl.remove(); lockEl = null; focus(); } }
  const bootView = (t) => { const b = h('div', { className: 'boot' }, Ic('logo'), t ? h('span', { className: 'row', style: 'gap:16px' }, h('i', { className: 'ring' }), t) : h('i', { className: 'ring' })); root.append(b); return b; };
  function boot() { const b = bootView(); setTimeout(() => { b.style.opacity = '0'; setTimeout(() => b.remove(), 300); }, 900); }
  function shutDown(again) { if (shutDown.on) return; shutDown.on = true; shutFly(); shutMenu(); if (dlg) dlg.end(null); [...wins.values()].forEach((w) => w.close()); const b = bootView(again ? 'Restarting' : 'Shutting down'); setTimeout(() => { shutDown.on = false; b.remove(); if (again && pc.open) { boot(); icons.firstChild.focus(); } else close(); }, 700); }

  // ------------------------------------------------------------------ windows
  const topWin = () => [...wins.values()].filter((w) => w.el.style.display !== 'none').sort((a, b) => b.el.style.zIndex - a.el.style.zIndex)[0];
  const mark = () => { const t = topWin(); wins.forEach((w) => w.el.classList.toggle('cur', w === t)); taskbar(); };
  function front(w) { w.el.style.display = 'flex'; if (topWin() !== w || !w.el.style.zIndex) w.el.style.zIndex = ++z; mark(); if (!w.el.contains(document.activeElement)) focus(); }
  function hide(w) { w.el.style.display = 'none'; mark(); focus(); }
  function esc() { if (menuEl) return shutMenu(); if (dlg) return dlg.end(null); if (fly) { shutFly(); return focus(); } const w = topWin(); if (w) { w.close(); const n = topWin(); if (n && !n.el.contains(document.activeElement)) focus(); } else close(); }
  function open(app, arg) {
    shutFly(); if (app.run) return app.run(); if (app.file && arg && files.get(arg)) seen({ f: arg });
    const same = [...wins.values()].find((w) => w.app.id === app.id && (app.id !== 'files' || w.loc === arg)); if (same) { front(same); if (arg !== undefined && same.go && app.id !== 'files') same.go(arg); return; }
    const id = ++seq, body = h('div', { className: 'body' }), n = wins.size % 6, W = desk.clientWidth, H = desk.clientHeight, ww = Math.min(app.w || 760, W - 24), hh = Math.min(app.h || 520, H - 24), title = h('span'), ico = h('i', { className: 'ic' });
    const bt = (icon, t, f, c = '') => h('button', { className: c, title: t, 'aria-label': t, onclick: f }, I(icon)), mx = bt('max', 'Full size', () => grow()), head = h('header', {}, ico, title, bt('min', 'Minimise', () => hide(w)), mx, bt('x', 'Close (Esc)', () => w.close(), 'cl'));
    const el = h('section', { className: 'win', style: `left:${Math.max(4, Math.round((W - ww) / 2 + (n - 1) * 26))}px;top:${Math.max(2, Math.round((H - hh) / 2.4 + (n - 1) * 24))}px;width:${ww}px;height:${hh}px` }, head, body);
    let stop = null, was = null; const grow = (on = !el.classList.contains('max')) => { el.classList.toggle('max', on); mx.firstChild.innerHTML = LINE[on ? 'rest' : 'max']; mx.title = on ? 'Smaller' : 'Full size'; };
    const w = { app, el, loc: '', icon: app.icon, name: app.name, title(t, icon) { w.name = t; title.textContent = t; el.setAttribute('aria-label', t); if (icon) { w.icon = icon; ico.innerHTML = ICON[icon]; } if (wins.has(id)) taskbar(); }, close() { if (!wins.has(id)) return; wins.delete(id); if (typeof stop === 'function') stop(); el.remove(); mark(); const t = topWin(); if (!el.back || !el.back.isConnected || (t && !t.el.contains(el.back))) focus(); else el.back.focus({ preventScroll: true }); } };
    el.back = document.activeElement; w.title(app.name, app.icon);
    let d = null, side = null; const px = (e) => { const r = desk.getBoundingClientRect(); return [e.clientX - r.left, e.clientY - r.top]; };
    head.addEventListener('pointerdown', (e) => { if (e.target.closest('button') || e.button) return; const [x, y] = px(e); d = { x, y, dx: x - el.offsetLeft, dy: y - el.offsetTop, moved: false }; head.setPointerCapture(e.pointerId); });
    head.addEventListener('pointermove', (e) => {
      if (!d) return; const [x, y] = px(e); if (!d.moved && Math.hypot(x - d.x, y - d.y) < 5) return; d.moved = true;
      if (el.classList.contains('max') || was) { const k = (d.dx || 1) / el.offsetWidth, s = was || { w: parseFloat(el.style.width), h: parseFloat(el.style.height) }; grow(false); was = null; el.style.width = `${s.w}px`; el.style.height = `${s.h}px`; d.dx = s.w * k; d.dy = Math.min(d.dy, 20); }
      el.style.left = `${Math.max(60 - el.offsetWidth, Math.min(desk.clientWidth - 60, x - d.dx))}px`; el.style.top = `${Math.max(0, Math.min(desk.clientHeight - 36, y - d.dy))}px`;
      side = y < 4 ? 'max' : x < 6 ? 'l' : x > desk.clientWidth - 6 ? 'r' : null; snap.style.cssText = side ? `display:block;z-index:${el.style.zIndex - 1};top:6px;bottom:6px;left:${side === 'r' ? '50%' : '6px'};right:${side === 'l' ? '50%' : '6px'}` : '';
    });
    for (const t of ['pointerup', 'pointercancel']) head.addEventListener(t, () => { if (d && side) { const s = { w: el.offsetWidth, h: el.offsetHeight }; if (side === 'max') grow(true); else { was = s; el.style.left = side === 'l' ? '0px' : `${desk.clientWidth / 2}px`; el.style.top = '0px'; el.style.width = `${desk.clientWidth / 2}px`; el.style.height = `${desk.clientHeight}px`; } } d = side = null; snap.style.cssText = ''; });
    head.addEventListener('dblclick', (e) => { if (!e.target.closest('button')) grow(); });
    for (const [k, css] of [['e', 'right:0;top:8px;bottom:8px;width:6px;cursor:ew-resize'], ['w', 'left:0;top:8px;bottom:8px;width:5px;cursor:ew-resize'], ['s', 'bottom:0;left:8px;right:8px;height:6px;cursor:ns-resize'], ['n', 'top:0;left:8px;right:150px;height:4px;cursor:ns-resize'], ['se', 'right:0;bottom:0;width:14px;height:14px;cursor:nwse-resize'], ['sw', 'left:0;bottom:0;width:12px;height:12px;cursor:nesw-resize']]) {
      const g = h('div', { className: 'grip', style: css }); let s = null; g.addEventListener('pointerdown', (e) => { const [x, y] = px(e); s = { x, y, l: el.offsetLeft, t: el.offsetTop, w: el.offsetWidth, h: el.offsetHeight }; g.setPointerCapture(e.pointerId); });
      g.addEventListener('pointermove', (e) => { if (!s) return; const [x, y] = px(e), dx = x - s.x, dy = y - s.y; if (k.includes('e')) el.style.width = `${Math.max(280, s.w + dx)}px`; if (k.includes('s')) el.style.height = `${Math.max(160, s.h + dy)}px`; if (k.includes('w')) { const q = Math.max(280, s.w - dx); el.style.width = `${q}px`; el.style.left = `${s.l + s.w - q}px`; } if (k === 'n') { const q = Math.max(160, Math.min(s.h + s.t, s.h - dy)); el.style.height = `${q}px`; el.style.top = `${s.t + s.h - q}px`; } });
      for (const t of ['pointerup', 'pointercancel']) g.addEventListener(t, () => { s = null; }); el.append(g);
    }
    el.addEventListener('pointerdown', () => { if (topWin() !== w) { el.style.zIndex = ++z; mark(); } }); if (small()) grow(true);
    desk.append(el); wins.set(id, w); if (app.id === 'files') { const t = w.title; w.loc = arg || 'home'; w.title = (a, b) => { w.loc = w.at ? w.at() : w.loc; t(a, b); }; } front(w); stop = app.build(body, arg, w);
    if (!body.contains(document.activeElement)) body.querySelector('button, input, canvas[tabindex]')?.focus(); // the keyboard works in the new window at once
  }

  // ------------------------------------------------------------------ programs
  const note = (t) => h('p', { className: 'dim', textContent: t, style: 'margin:0' });
  async function get(url) { const r = await fetch(url); if (r.status === 404) return null; if (!r.ok) throw new Error(r.status); return r.json(); }
  const offline = (e) => note(e && e.message === '429' ? 'This service is busy right now. Please try again in a minute.' : 'Could not reach the internet. Please check the connection and try again.');

  function catalogue(body) {
    const q = h('input', { className: 'grow', type: 'search', placeholder: 'Title, author or subject', 'aria-label': 'Search the books' }), list = h('div', { className: 'list' }), count = note('');
    const show = () => {
      if (!host.books) { list.replaceChildren(h('button', { className: 'b go', textContent: 'Open the book search', onclick: () => go('/search') })); return; }
      const words = q.value.toLowerCase().split(/\s+/).filter(Boolean);
      const hit = host.books.filter((b) => { const s = `${b.t} ${b.a} ${b.c}`.toLowerCase(); return words.every((w) => s.includes(w)); });
      count.textContent = `${hit.length} of ${host.books.length} books${hit.length > 60 ? ' – the first 60 are shown' : ''}`;
      list.replaceChildren(...hit.slice(0, 60).map((b) => h('button', { className: 'item', onclick: () => go(`/book/${b.i}`) }, h('b', { textContent: b.t }), h('small', { textContent: `${b.a} · ${b.c}${b.f ? ' · free to read here' : ''}` }))));
      if (!hit.length) list.append(note('No book found. Try fewer or other words.'));
    };
    q.oninput = show; catalogue.refresh = show; body.append(h('div', { className: 'row' }, q), count, list); show(); q.focus();
  }
  function wiki(body) {
    const q = h('input', { className: 'grow', type: 'search', placeholder: 'What do you want to know?', 'aria-label': 'Search the encyclopedia' });
    const lang = h('select', { 'aria-label': 'Language' }, ...[['en', 'English'], ['ur', 'اردو'], ['hi', 'हिन्दी'], ['ar', 'العربية']].map(([v, t]) => h('option', { value: v, textContent: t }))), out = h('div', { className: 'list' });
    const api = (p) => get(`https://${lang.value}.wikipedia.org/w/api.php?${new URLSearchParams({ format: 'json', origin: '*', action: 'query', ...p })}`);
    let turn = 0;
    const article = async (title) => {
      const me = ++turn; out.replaceChildren(note('Opening…'));
      try {
        const r = await api({ prop: 'extracts|pageimages', explaintext: '1', redirects: '1', pithumbsize: '480', titles: title }); if (me !== turn) return;
        const pg = Object.values(r.query.pages)[0], art = h('article', { dir: /ur|ar/.test(lang.value) ? 'rtl' : 'ltr' }, h('h2', { textContent: pg.title }));
        if (pg.thumbnail) art.append(h('img', { src: pg.thumbnail.source, alt: '' }));
        for (const line of (pg.extract || 'This page has no text.').split('\n')) { const m = line.match(/^(=+)\s*(.*?)\s*=+$/); if (m) art.append(h('h3', { textContent: m[2] })); else if (line.trim()) art.append(h('p', { textContent: line })); }
        const url = `https://${lang.value}.wikipedia.org/wiki/${encodeURIComponent(pg.title.replace(/ /g, '_'))}`;
        out.replaceChildren(h('div', { className: 'row' }, h('button', { className: 'b', textContent: '‹ Results', onclick: find })), art, inApp ? note(`Text: Wikipedia, CC BY-SA 4.0 · ${url}`) : h('p', { className: 'dim' }, 'Text: Wikipedia, CC BY-SA 4.0 · ', h('a', { href: url, target: '_blank', rel: 'noopener', textContent: 'open the original page' })));
        body.scrollTop = 0;
      } catch (e) { if (me === turn) out.replaceChildren(offline(e)); }
    };
    const find = async () => {
      if (!q.value.trim()) return; const me = ++turn; out.replaceChildren(note('Searching…'));
      try {
        const r = await api({ list: 'search', srsearch: q.value, srlimit: '12' }); if (me !== turn) return;
        const s = (r.query && r.query.search) || [];
        out.replaceChildren(...(s.length ? s.map((x) => h('button', { className: 'item', onclick: () => article(x.title) }, h('b', { textContent: x.title }), h('small', { textContent: `${plain(x.snippet)}…` }))) : [note('Nothing found. Try other words.')]));
      } catch (e) { if (me === turn) out.replaceChildren(offline(e)); }
    };
    q.onkeydown = (e) => { if (e.key === 'Enter') find(); };
    body.append(h('div', { className: 'row' }, q, lang, h('button', { className: 'b go', textContent: 'Search', onclick: find })), out); q.focus();
  }
  /** The same dictionary page as plain text, for when the definitions service does not answer. */
  async function fromText(w) {
    const r = await get(`https://en.wiktionary.org/w/api.php?${new URLSearchParams({ format: 'json', origin: '*', action: 'query', prop: 'extracts', explaintext: '1', redirects: '1', titles: `${w}|${w.toLowerCase()}` })}`), en = [];
    for (const pg of Object.values((r.query && r.query.pages) || {})) {
      let on = false, part = null, first = false;
      for (const line of (pg.extract || '').split('\n').map((x) => x.trim()).filter(Boolean)) {
        const m = line.match(/^(=+)\s*(.*?)\s*=+$/);
        if (m) { if (m[1].length === 2) on = m[2] === 'English'; part = on && /^(Noun|Verb|Adjective|Adverb|Pronoun|Preposition|Conjunction|Interjection|Determiner|Numeral|Proper noun|Phrase)$/.test(m[2]) ? { partOfSpeech: m[2], definitions: [] } : null; if (part) en.push(part); first = true; } else if (part && !first) part.definitions.push({ definition: line }); else first = false; // the first line only repeats the word
      }
      if (en.length) break;
    }
    return { en: en.filter((p) => p.definitions.length) };
  }
  function dictionary(body) {
    const q = h('input', { className: 'grow', type: 'search', placeholder: 'An English word', 'aria-label': 'Word' }), out = h('div', { className: 'list' }); let turn = 0;
    const find = async () => {
      const w = q.value.trim(); if (!w) return; const me = ++turn; out.replaceChildren(note('Looking it up…'));
      try {
        const page = (x) => get(`https://en.wiktionary.org/api/rest_v1/page/definition/${encodeURIComponent(x)}`).catch(() => null);
        const r = (await page(w)) || (w !== w.toLowerCase() ? await page(w.toLowerCase()) : null) || (await fromText(w)); if (me !== turn) return;
        const parts = (r && r.en) || [];
        out.replaceChildren(...(parts.length ? parts.map((p) => { const ol = h('ol', { style: 'margin:4px 0 8px;padding-left:22px' }); p.definitions.map((d) => plain(d.definition)).filter(Boolean).slice(0, 8).forEach((t) => ol.append(h('li', { textContent: t }))); return h('div', {}, h('b', { textContent: p.partOfSpeech }), ol); }) : [note(`"${w}" was not found. Please check the spelling.`)]), parts.length ? note('From Wiktionary, CC BY-SA 4.0') : '');
      } catch (e) { if (me === turn) out.replaceChildren(offline(e)); }
    };
    q.onkeydown = (e) => { if (e.key === 'Enter') find(); };
    body.append(h('div', { className: 'row' }, q, h('button', { className: 'b go', textContent: 'Look up', onclick: find })), out); q.focus();
  }
  /** Text documents: everything is kept while writing, as files in Documents (or where they were made). */
  function notes(body, id, win) {
    const ta = h('textarea', { placeholder: 'Write here…', 'aria-label': 'Text', 'data-focus': '1', style: 'flex:1' }), list = h('div', { className: 'list' }), state = note(''); let cur = null, t = 0;
    const all = () => files.all().filter((r) => r.kind === 'txt').sort((a, b) => b.date - a.date), auto = (r) => /^New text document( \(\d+\))?\.txt$/.test(r.name);
    const flush = () => { clearTimeout(t); if (!cur || !cur.dirty) return; const r = files.get(cur.id); if (!r) return; cur.dirty = false; files.set(cur.id, { text: ta.value, date: Date.now(), ...(auto(r) && ta.value.trim() ? { name: `${files.title(ta.value)}.txt` } : {}) }); state.textContent = 'Saved'; };
    const draw = () => { if (cur && !files.all().some((r) => r.id === cur.id)) { cur = null; ta.value = ''; } list.replaceChildren(...all().map((r) => h('button', { className: `item${cur && r.id === cur.id ? ' on' : ''}`, textContent: r.name.replace(/\.txt$/, ''), onclick: () => pick(r.id) }))); win.title(cur ? `${files.get(cur.id).name} – Notepad` : 'Notepad', 'notes'); };
    const pick = (x) => { flush(); const r = files.get(x); if (!r) return; cur = { id: x }; ta.value = r.text || ''; state.textContent = 'Kept in this browser only'; draw(); ta.focus(); };
    ta.oninput = () => { if (!cur) { const v = ta.value; cur = { id: files.add({ parent: 'documents', kind: 'txt', name: 'New text document.txt', text: '' }).id }; ta.value = v; } cur.dirty = true; state.textContent = 'Saving…'; clearTimeout(t); t = setTimeout(flush, 500); };
    const file = () => { flush(); if (!cur) return; const r = files.get(cur.id), u = URL.createObjectURL(new Blob([r.text], { type: 'text/plain' })); h('a', { href: u, download: r.name }).click(); setTimeout(() => URL.revokeObjectURL(u), 5000); };
    body.append(h('div', { className: 'row' }, h('button', { className: 'b go', textContent: '+ New', onclick: () => pick(files.add({ parent: 'documents', kind: 'txt', name: 'New text document.txt', text: '' }).id) }), inApp ? null : h('button', { className: 'b', textContent: 'Save to my device', onclick: file }), h('button', { className: 'b', textContent: 'Delete', onclick: () => { if (cur) trash({ rec: files.get(cur.id), name: files.get(cur.id).name }, kit); } }), state), h('div', { className: 'split' }, list, ta));
    const first = all()[0]; if (id) pick(id); else if (first) pick(first.id); else draw(); ta.focus(); win.go = (x) => x && pick(x); const off = files.on(draw); return () => { off(); flush(); };
  }
  function calculator(body) {
    const inp = h('input', { inputMode: 'text', style: 'font-size:22px;text-align:right', 'aria-label': 'Calculation' }), res = h('div', { style: 'text-align:right;font-size:28px;font-weight:700;min-height:42px;overflow-wrap:anywhere', role: 'status' }), hist = h('div', { className: 'list' });
    let deg = true; const mode = h('button', { className: 'b', textContent: 'Degrees', onclick: () => { deg = !deg; mode.textContent = deg ? 'Degrees' : 'Radians'; live(); } });
    const live = () => { try { res.textContent = inp.value.trim() ? `= ${calculate(inp.value, deg)}` : ''; res.style.color = ''; } catch (_) { res.textContent = ''; } };
    const run = () => { if (!inp.value.trim()) return; try { const v = calculate(inp.value, deg), t = inp.value; hist.prepend(h('button', { className: 'item', textContent: `${t} = ${v}`, onclick: () => { inp.value = t; live(); } })); while (hist.children.length > 6) hist.lastChild.remove(); inp.value = String(v); res.textContent = ''; } catch (e) { res.textContent = e.message; res.style.color = 'var(--err)'; } };
    const put = (t) => { inp.setRangeText(t, inp.selectionStart, inp.selectionEnd, 'end'); live(); };
    const keys = ['7', '8', '9', '÷', 'sin(', '4', '5', '6', '×', 'cos(', '1', '2', '3', '-', 'tan(', '0', '.', '(', ')', '+', '√(', '^', '%', '!', 'π', 'log(', 'ln(', '⌫', 'C', '='];
    inp.oninput = live; inp.onkeydown = (e) => { if (e.key === 'Enter' || e.key === '=') { e.preventDefault(); run(); } };
    body.append(h('div', { className: 'row' }, mode), inp, res, h('div', { className: 'calc' }, ...keys.map((k) => h('button', { className: k === '=' ? 'b go' : 'b', textContent: k.replace('(', k.length > 1 ? '' : '('), onclick: () => { if (k === '=') run(); else if (k === 'C') { inp.value = ''; live(); } else if (k === '⌫') { const s = inp.selectionStart; if (s) { inp.setRangeText('', s - 1, inp.selectionEnd, 'end'); live(); } } else put(k); } }))), hist); if (!small()) inp.focus();
  }
  function code(body) {
    const first = '<h1 id="t">Hello, reader!</h1>\n<button onclick="more()">Read a page</button>\n\n<style>\n  body { font-family: sans-serif; text-align: center; background: #eef2ff }\n  button { padding: 10px 20px; font-size: 16px }\n</style>\n\n<script>\n  let pages = 0;\n  function more() {\n    pages++;\n    t.textContent = "You have read " + pages + " pages";\n  }\n</script>';
    const ta = h('textarea', { value: load('bv_pc_code', first), spellcheck: false, 'aria-label': 'Your code', style: 'font:14px/1.5 ui-monospace,Consolas,monospace;white-space:pre;overflow:auto' }), view = h('div');
    // the reader's own page runs in a closed box: no access to this website, its account or its data
    const run = () => { save('bv_pc_code', ta.value); view.replaceChildren(h('iframe', { sandbox: 'allow-scripts', title: 'Result', srcdoc: ta.value })); };
    ta.onkeydown = (e) => { if (e.key === 'Enter' && (e.ctrlKey || e.metaKey)) { e.preventDefault(); run(); } };
    body.append(h('div', { className: 'row' }, h('button', { className: 'b go', textContent: '▶ Run', onclick: run }), h('button', { className: 'b', textContent: 'Start again', onclick: () => { ta.value = first; run(); } }), note('HTML, CSS and JavaScript · Ctrl+Enter runs it')), h('div', { className: 'split code' }, ta, view)); run(); ta.focus();
  }
  function web(body) {
    const q = h('input', { className: 'grow', type: 'search', placeholder: 'Search the internet', 'aria-label': 'Search the internet' });
    const to = (u) => window.open(u, '_blank', 'noopener');
    const find = () => { if (q.value.trim()) to(`https://www.google.com/search?q=${encodeURIComponent(q.value.trim())}`); };
    q.onkeydown = (e) => { if (e.key === 'Enter') find(); };
    const sites = [['Google Scholar', 'Research papers', 'https://scholar.google.com'], ['Project Gutenberg', 'Free classic books', 'https://www.gutenberg.org'], ['Open Library', 'A page for every book', 'https://openlibrary.org'], ['Khan Academy', 'Free lessons', 'https://www.khanacademy.org'], ['Rekhta', 'Urdu poetry and books', 'https://www.rekhta.org'], ['MDN Web Docs', 'Learn web programming', 'https://developer.mozilla.org']];
    body.append(h('div', { className: 'row' }, q, h('button', { className: 'b go', textContent: 'Search', onclick: find })), note('Websites open in a new browser tab. Your seat here is kept.'), h('div', { className: 'list' }, ...sites.map(([t, s, u]) => h('button', { className: 'item', onclick: () => to(u) }, h('b', { textContent: t }), h('small', { textContent: s }))))); q.focus();
  }
  /** Opens in its own window, like a PDF on a laptop. An older app that gives no address opens its own reader. */
  function openBook(b) {
    seen({ b: { i: b.i, t: b.t, a: b.a, s: b.s, f: b.f } }); if (!b.s) return go(`/book/${b.i}`); if (!host.sample) return go(`/sample/${b.i}`);
    open({ id: `pdf-${b.i}`, name: `${b.t}.pdf`, icon: 'pdf', w: 1000, h: 2000, build: (body) => reader(body, b, host.sample + encodeURIComponent(b.i), kit) });
  }
  const game = (id, name, w = 620, hh = 600) => ({ id: `g-${id}`, name, icon: id, game: true, w, h: hh, build: (body) => GAMES[id](body, kit) });
  const APPS = [
    { id: 'files', name: 'Explorer', icon: 'explorer', w: 980, h: 620, build: (body, loc, win) => { if (/^d(:|$)/.test(loc || '')) warm().catch(() => {}); return explorer(body, loc, kit, win); } },
    { id: 'books', name: 'Book Search', icon: 'search', build: catalogue },
    { id: 'wiki', name: 'Encyclopedia', icon: 'wiki', build: wiki, w: 820, h: 580 },
    { id: 'ai', name: 'AI Assistant', icon: 'ai', run: () => go('/assistant') },
    { id: 'notes', name: 'Notepad', icon: 'notes', build: notes, file: true },
    { id: 'dict', name: 'Dictionary', icon: 'dict', build: dictionary, w: 620 },
    { id: 'code', name: 'Code Lab', icon: 'code', build: code, w: 920, h: 580 },
    { id: 'calc', name: 'Calculator', icon: 'calc', build: calculator, w: 420, h: 640 },
    { id: 'web', name: 'Internet', icon: 'web', build: web, w: 640, when: () => !inApp },
    { id: 'mine', name: 'My Library', icon: 'mine', run: () => go('/library') },
    { id: 'photos', name: 'Photos', icon: 'photos', build: (body, a, win) => photos(body, a, kit, win), w: 900, h: 600 },
    { id: 'player', name: 'Music', icon: 'player', build: (body, a, win) => player(body, a, kit, win), w: 520, h: 600 },
    { id: 'settings', name: 'Settings', icon: 'settings', build: (body, a, win) => settings(body, a, kit, win), w: 940, h: 640 },
    game('pairs', 'Find the Pairs', 520, 600), game('worm', 'Bookworm', 620, 640), game('maths', 'Balloon Maths', 660, 600), game('word', 'Word Puzzle', 640, 560),
    game('noughts', 'Three in a Row', 480, 540), game('bricks', 'Brick Bounce', 660, 600), game('slide', 'Number Slide', 460, 520), game('paint', 'Paint', 900, 640),
  ];

  function openPc() {
    if (pc.open) return; if (!root) build();
    pc.open = true; root.style.display = 'flex'; requestAnimationFrame(() => root.classList.add('on'));
    onOpen(); post({ type: 'pc', on: true });
    try { window.focus(); } catch (_) { /* not allowed */ }
    if (!wins.size) boot(); drawIcons(); (wins.size ? focus() : icons.firstChild.focus()); icons.scrollTop = 0;
    if (!load('bv_pc_tip', 0) && !S.single && !kit.touch) { save('bv_pc_tip', 1); setTimeout(() => toast('Double-click an icon to open it, or choose it and press Enter.'), 1500); }
  }
  function close() {
    if (!pc.open) return; pc.open = false; shutFly(); shutMenu(); if (lockEl) { lockEl.remove(); lockEl = null; } wins.forEach((w) => { if (w.app.id === 'player') w.close(); }); root.classList.remove('on'); setTimeout(() => { if (!pc.open) root.style.display = 'none'; }, 250);
    if (document.activeElement) document.activeElement.blur();
    post({ type: 'pc', on: false }); onClose();
  }
  /** The app's answer: it has hidden its own buttons (full), the reader's first name, and the catalogue. */
  function setHost(d) {
    if (d.full) { document.documentElement.style.setProperty('--pc-top', `${d.top || 0}px`); document.documentElement.style.setProperty('--pc-bottom', `${d.bottom || 0}px`); }
    if (d.sample) host.sample = d.sample; if (d.user) host.user = String(d.user).slice(0, 24);
    if (Array.isArray(d.books)) { host.books = d.books; if ([...wins.values()].some((w) => w.app.id === 'books')) catalogue.refresh(); hostSubs.forEach((f) => f()); }
  }
  /** Puts the keyboard back on the front program (or the desktop). */
  function focus() { try { window.focus(); } catch (_) { /* not allowed */ } if (lockEl) return lockEl.focus(); const w = topWin(); ((w && (w.el.querySelector('[data-focus]') || w.el.querySelector('.main .it.on') || w.el.querySelector('.main .it') || w.el.querySelector('.body input, .body textarea, .body button'))) || icons.querySelector('.on') || icons.firstChild).focus(); }
  const pc = { open: false, show: openPc, close, setHost, esc, focus };
  return pc;
}
