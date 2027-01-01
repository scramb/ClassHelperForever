// Runs tests.lua in the Lua VM fengari, with the addon files loaded in .toc order: once per class, spec and language.
const fs = require("fs"), path = require("path");
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require("fengari");
const root = path.join(__dirname, "..");
const toc = fs.readFileSync(path.join(root, "ClassHelperForever.toc"), "utf8").split(/\r?\n/).filter(l => l && !l.startsWith("#"));
const classes = ["DRUID", "HUNTER", "MAGE", "PALADIN", "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR"];

function run(locale, cls, spec) {
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  const global = (name, push) => { push(); lua.lua_setglobal(L, to_luastring(name)); };
  const load = (file, args) => {
    const src = fs.readFileSync(file);
    if (lauxlib.luaL_loadbuffer(L, new Uint8Array(src), src.length, to_luastring("@" + path.basename(file))) !== lua.LUA_OK)
      throw new Error(to_jsstring(lua.lua_tostring(L, -1)));
    const before = lua.lua_gettop(L);
    args();
    if (lua.lua_pcall(L, lua.lua_gettop(L) - before, 0, 0) !== lua.LUA_OK) throw new Error(to_jsstring(lauxlib.luaL_tolstring(L, -1)));
  };
  global("TEST_LOCALE", () => lua.lua_pushstring(L, to_luastring(locale)));
  global("TEST_CLASS", () => lua.lua_pushstring(L, to_luastring(cls)));
  global("TEST_SPEC", () => lua.lua_pushinteger(L, spec));
  global("NS", () => lua.lua_newtable(L));
  load(path.join(__dirname, "atlases.lua"), () => {});
  load(path.join(__dirname, "mock.lua"), () => {});
  for (const f of toc)
    load(path.join(root, f.replace(/\\/g, "/")), () => {
      lua.lua_pushstring(L, to_luastring("ClassHelperForever"));
      lua.lua_getglobal(L, to_luastring("NS"));
    });
  load(path.join(__dirname, "tests.lua"), () => {});
}

// "node run.js deDE" runs one language, so they can run side by side.
const locales = process.argv.length > 2 ? process.argv.slice(2) : ["enUS", "deDE"];
let failed = 0, runs = 0;
for (const locale of locales)
  for (const cls of [...classes, "DEATHKNIGHT"])
    for (const spec of [1, 2, 3]) {
      try { runs++; run(locale, cls, spec); }
      catch (e) { failed++; console.error(`FAILED ${locale} ${cls} ${spec}: ${e.message}`); }
    }
if (failed) process.exit(1);
console.log(`All ${runs} runs passed (${locales.join(", ")}).`);
