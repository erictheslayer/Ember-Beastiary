-- Ember Bestiary: languages. Texts are written in English everywhere else, and
-- EB.T swaps them for the client's language when there's a translation here.

EmberBestiary = {}
local EB = EmberBestiary
local client = GetLocale and GetLocale() or "enUS"
local chinese = client == "zhCN" or client == "zhTW"
EB.CLIENT = client

local ZH = {
  ["something went wrong:"] = "出错了：",
  ["Health"] = "生命值",
  ["Killed"] = "击杀",
  ["version %s. Hits with a number: %d, without: %d, looks: %d"] = "版本 %s。带数字的伤害：%d，不带数字：%d，读取次数：%d",
  ["last hit %s"] = "上次伤害 %s",
  ["reading the combat log (%s)"] = "正在读取战斗记录（%s）",
  ["no creature targeted."] = "没有选中生物。",
  ["%s, level %s, %d%%"] = "%s，等级 %s，%d%%",
  ["damage seen: %d"] = "已记录伤害：%d",
  ["from full health"] = "从满血开始",
  ["skipped"] = "已跳过",
  ["known: between %s and %s after %d fights"] = "已知：%s 到 %s 之间，共 %d 场战斗",
  ["game's own target bar: found"] = "游戏自带目标血条：已找到",
  ["game's own target bar: not found, using my own bar"] = "游戏自带目标血条：未找到，使用插件自己的血条",
  ["client language: %s"] = "客户端语言：%s",
  ["you're not in a party or raid. Join one with somebody who has Ember Bestiary, or type /beast guild to send your book to your guild."] = "你不在小队或团队中。请与同样安装了 Ember Bestiary 的玩家组队，或输入 /beast guild 把图鉴发送给公会。",
  ["sending %d creatures to your group, about %d seconds. It pauses while you fight."] = "正在向队伍发送 %d 条生物记录，约需 %d 秒。战斗时会暂停。",
  ["you're not in a guild."] = "你没有加入公会。",
  ["still sending, try again in a moment."] = "仍在发送中，请稍后再试。",
  ["sending %d creatures to guild members who are online and have the addon, about %d seconds."] = "正在向在线且安装了本插件的公会成员发送 %d 条生物记录，约需 %d 秒。",
  ["got %d new creatures or levels from %s."] = "获得 %d 条新的生物或等级记录，来自 %s。",
  ["%s had nothing you didn't know."] = "%s 没有你不知道的记录。",
  ["%s plays in another language and sent creatures without an ID, so they can't be matched. An ID is added when a creature is met again."] = "%s 使用其他语言的客户端，发来的生物没有编号，无法匹配。再次遇到生物时会自动添加编号。",
  ["got health for %d creatures from %s, who plays in another language. You'll see it when you meet them."] = "获得 %d 个生物的生命值，来自使用其他语言的 %s。遇到这些生物时会显示。",
  ["creature ID: %s"] = "生物编号：%s",
  ["none"] = "无",
  ["deaths noticed: %d by message, %d by combat log, %d by target, %d by experience"] = "发现的死亡：消息 %d，战斗记录 %d，目标 %d，经验 %d",
  ["Learned from another player"] = "来自其他玩家的记录",
  ["That isn't text from Ember Bestiary's Export."] = "这不是 Ember Bestiary 导出的文本。",
  ["Search name, type or zone"] = "搜索名称、类型或地区",
  ["Newest"] = "最新",
  ["Name"] = "名称",
  ["Kills"] = "击杀",
  ["Creature"] = "生物",
  ["Level"] = "等级",
  ["Elite"] = "精英",
  ["Rare elite"] = "稀有精英",
  ["Rare"] = "稀有",
  ["Boss"] = "首领",
  ["learning"] = "学习中",
  ["Last seen in %s"] = "最后见于：%s",
  ["not known yet"] = "尚未得知",
  ["%s health"] = "%s 生命值",
  [" (give or take %d%%)"] = "（误差约 %d%%）",
  ["Level %s"] = "等级 %s",
  ["Empty so far. Target and fight something."] = "还没有记录。选中生物并开始战斗吧。",
  ["Nothing found."] = "没有找到。",
  ["Creatures: %d, page %d of %d"] = "生物：%d，第 %d 页，共 %d 页",
  ["Close"] = "关闭",
  ["Export"] = "导出",
  [" (part %d of %d)"] = "（第 %d 部分，共 %d 部分）",
  ["Next part"] = "下一部分",
  ["the book is empty, so there's nothing to export."] = "图鉴是空的，没有可导出的内容。",
  ["Press Ctrl+C to copy, then paste it to a friend or in a text file. %d creatures and levels, %d with health you measured."] = "按 Ctrl+C 复制，然后粘贴给朋友或保存到文本文件。共 %d 条记录，其中 %d 条有你测得的生命值。",
  ["Import"] = "导入",
  ["Click the box, press Ctrl+V to paste the exported text, then click Import. Your own numbers and kills are kept."] = "点击输入框，按 Ctrl+V 粘贴导出的文本，然后点击“导入”。你自己的数据和击杀数会保留。",
  ["Read %d, and %d of them were new to you."] = "读取了 %d 条，其中 %d 条是新的。",
  [" Some of the text was missing, so copy it again to get the rest."] = " 部分文本缺失，请重新复制以获取其余内容。",
  [" %d were skipped, because they're in another language and have no ID."] = " 跳过了 %d 条，因为是其他语言且没有编号。",
  [" %d are in another language and show up when you meet them."] = " 有 %d 条是其他语言，遇到这些生物时会显示。",
  [" You can paste another part."] = " 可以继续粘贴其他部分。",
  ["Sync group"] = "同步队伍",
  ["Send to guild"] = "发送给公会",
  ["Click to open the book"] = "点击打开图鉴",
  ["health on your target: on."] = "目标生命值：开启。",
  ["health on your target: off."] = "目标生命值：关闭。",
  ["health when you point at a creature: on."] = "鼠标指向时显示生命值：开启。",
  ["health when you point at a creature: off."] = "鼠标指向时显示生命值：关闭。",
  ["my own movable bar: on."] = "可移动血条：开启。",
  ["my own movable bar: off."] = "可移动血条：关闭。",
  ["syncing by itself when you join a group: on."] = "组队时自动同步：开启。",
  ["syncing by itself when you join a group: off."] = "组队时自动同步：关闭。",
  ["forgot %s."] = "已删除 %s。",
  ["target a creature first, or type its exact name after /beast forget."] = "请先选中一个生物，或在 /beast forget 后输入它的完整名称。",
  ["window and bar are back in place. The book is untouched."] = "窗口和血条已复位。图鉴没有改动。",
  ["/beast opens or closes the book"] = "/beast 打开或关闭图鉴",
  ["/beast wolf finds every creature with wolf in its name"] = "/beast 狼 查找名称中带“狼”的生物",
  ["/beast sync swaps books with your group. /beast auto turns doing that by itself on or off"] = "/beast sync 与队伍交换图鉴。/beast auto 开启或关闭自动同步",
  ["/beast guild sends your book to your guild"] = "/beast guild 把图鉴发送给公会",
  ["/beast export and /beast import share the book as text"] = "/beast export 和 /beast import 以文本形式分享图鉴",
  ["/beast show turns the health on your target on or off"] = "/beast show 开启或关闭目标生命值",
  ["/beast tip turns the health in the mouse-over box on or off"] = "/beast tip 开启或关闭鼠标提示中的生命值",
  ["/beast bar uses my own movable bar instead of the target frame"] = "/beast bar 使用可移动血条代替目标框体",
  ["/beast forget removes your target from the book"] = "/beast forget 从图鉴中删除当前目标",
  ["/beast check shows what the addon sees, if something looks wrong"] = "/beast check 显示诊断信息，用于排查问题",
  ["/beast reset puts the window and bar back in place"] = "/beast reset 复位窗口和血条",
}

function EB.T(text, ...)
  text = chinese and ZH[text] or text
  if select("#", ...) > 0 then return string.format(text, ...) end
  return text
end

-- Creatures have different names in each language, so a name from another one
-- must not go in the book. It's matched by number instead (see Ids.lua).
-- The letters tell which is which.
local function Script(s)
  if string.find(s, "[\228-\233][\128-\191][\128-\191]") then return "han" end
  if string.find(s, "[\234-\237][\128-\191][\128-\191]") then return "hangul" end
  if string.find(s, "[\208-\209][\128-\191]") then return "cyrillic" end
  return "latin"
end
local mine = chinese and "han" or client == "koKR" and "hangul" or client == "ruRU" and "cyrillic" or "latin"
function EB.SameLanguage(name) return Script(name) == mine end

-- Shortens to a width. A Chinese or Korean letter is as wide as two others.
function EB.Cut(s, max)
  local out, width = "", 0
  for letter in string.gmatch(s, "[%z\1-\127\194-\244][\128-\191]*") do
    width = width + (string.len(letter) >= 3 and 2 or 1)
    if width > max then return out .. ".." end
    out = out .. letter
  end
  return s
end

-- "You have slain Wolf!" in the client's own words, plus the two we know.
local SLAIN = { "^You have slain (.+)!$", "^你杀死了(.+)！$", "^你杀死了(.+)!$" }
if type(SELFKILLOTHER) == "string" and string.find(SELFKILLOTHER, "%%s") then
  local p = string.gsub(SELFKILLOTHER, "([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
  table.insert(SLAIN, 1, "^" .. string.gsub(p, "%%s", "(.+)") .. "$")
end
-- "Wolf dies." and "Wolf dies, you gain 90 experience."
local DIES = { "^(.+) dies%.$", "^(.+)死亡了。$" }
local GAINS = { "^(.+) dies, you gain ", "^(.+)死亡，你获得" }
local function FirstMatch(line, patterns)
  for _, p in ipairs(patterns) do
    local _, _, name = string.find(line or "", p)
    if name then return name end
  end
end
function EB.Dies(line) return FirstMatch(line, DIES) end
function EB.Gains(line) return FirstMatch(line, GAINS) end
function EB.Slain(line)
  return FirstMatch(line, SLAIN)
end

-- "你击中狼造成12点伤害。", "你的惩击爆击狼造成90点神圣伤害。", "狼受到14点暗影伤害"
function EB.ReadChinese(line, p)
  for _, words in ipairs({ "造成", "造成了", "受到", "受到了" }) do
    local _, _, n = string.find(line, p .. " *" .. words .. " *(%d+)")
    if n then return tonumber(n) end
  end
end
