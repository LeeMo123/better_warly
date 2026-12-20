-----------------------------------------------------------------------
-- Craft Pot（智能锅）兼容
--
-- 问题 1（不高亮）：
--   Craft Pot 在 widgets/foodcrafting.lua 里把「锅已装满」写死成 4 个食材：
--       if num_ing == 4 and recipe.correctCooker and recipe.reqsmatch then
--   便携锅改成 3 格后永远凑不到 4，于是放满 3 格也不会进入「已装满」分支，
--   满足条件的料理永远不高亮。这里把「装满」换成锅的真实格数。
--
-- 问题 2（补丁打错对象）：
--   Craft Pot 真正挂到 HUD 上的控件是 widgets/mousefoodcrafting.lua 里的
--   MouseFoodCrafting = Class(FoodCrafting, ...)。DST 的 Class() 会把基类的
--   字段「浅拷贝」到子类表（class.lua 里 c[i] = v），所以在子类被 require 之后
--   再改 FoodCrafting._UpdateFoodStats 是完全无效的 —— 子类表里存的是旧函数。
--   这里除了改基类，还遍历 ClassRegistry 把所有拷贝了旧函数的子类一并替换。
--
-- 问题 3（判定不对）：
--   Craft Pot 计算「能不能做」时固定传空锅名给配方判定
--   （components/knownfoods.lua 的 _ptest 里 pcall(test, '', names, tags)）。
--   这里让它带上真正的锅名。
--
-- 没装 Craft Pot 时自动跳过；普通 4 格锅的结果和原版完全一致。

-----------------------------------------------------------------------
-- 取锅的真实容量

local function GetContainerOf(cooker)
    if cooker == nil then
        return nil
    end
    -- host / 客户端 replica 本身就带 GetNumSlots
    if cooker.GetNumSlots ~= nil then
        return cooker
    end
    -- 传进来的是锅实体时，往下找容器组件
    if cooker.components ~= nil and cooker.components.container ~= nil then
        return cooker.components.container
    end
    if cooker.replica ~= nil and cooker.replica.container ~= nil then
        return cooker.replica.container
    end
    return nil
end

local function GetCookerCapacity(cooker)
    local container = GetContainerOf(cooker)
    if container ~= nil then
        local ok, n = pcall(container.GetNumSlots, container)
        if ok and type(n) == "number" and n > 0 then
            return n
        end
    end
    return 4
end

-----------------------------------------------------------------------
-- 替换某个类字段，并同步到所有从它继承了该字段的子类

-- 函数是值类型，不能往函数上挂标记（Lua 会报 attempt to index a function value），
-- 这里用弱 key 表记录「已经包装过哪些原函数」
local PATCHED_FUNCS = setmetatable({}, { __mode = "k" })

local function PatchField(package, field, make_wrapper)
    local ok, klass = pcall(require, package)
    if not ok or type(klass) ~= "table" then
        return false
    end
    local original = klass[field]
    if type(original) ~= "function" then
        return false
    end
    -- 已经包过就不再套一层（基类先被替换时，子类可能已经是同一份 wrapper）
    if PATCHED_FUNCS[original] then
        return true
    end
    PATCHED_FUNCS[original] = true

    local wrapper = make_wrapper(original)
    klass[field] = wrapper

    -- Class() 把基类字段浅拷贝进子类表，已建好的子类还握着旧函数，这里一并换掉
    local registry = GLOBAL.ClassRegistry
    if registry ~= nil then
        for subclass, inherited in pairs(registry) do
            if subclass ~= klass
                and type(inherited) == "table"
                and inherited[field] == original
                and subclass[field] == original
            then
                subclass[field] = wrapper
            end
        end
    end
    return true
end

-----------------------------------------------------------------------
-- 打补丁

local function PatchKnownFoods()
    -- 判定「能不能做」时带上真实的锅名
    PatchField("components/knownfoods", "_Test", function(_Test)
        return function(self, foodname, names, tags)
            local recipe = self._cookerRecipes ~= nil and self._cookerRecipes[foodname] or nil
            if recipe == nil or recipe.test == nil then
                return _Test(self, foodname, names, tags)
            end
            local success, result = pcall(recipe.test, self._cookerName or "", names, tags)
            return success and result ~= nil and result ~= false
        end
    end)
end

local function PatchFoodCrafting()
    -- 把「装满」从写死的 4 换成锅的真实格数
    local patched = PatchField("widgets/foodcrafting", "_UpdateFoodStats", function(_UpdateFoodStats)
        return function(self, ingdata, num_ing, inv_ings)
            -- 让组件知道当前开的是哪种锅（Craft Pot 自己从不调用 SetCooker）
            if self.knownfoods ~= nil and self._cookerName ~= nil then
                self.knownfoods._cookerName = self._cookerName
            end

            -- Craft Pot 只认 4 = 已装满，按真实格数装满时统一换成 4，
            -- 让它走「只看能做出来的菜」分支
            if num_ing > 0 and num_ing >= GetCookerCapacity(self._cooker) then
                num_ing = 4
            end

            return _UpdateFoodStats(self, ingdata, num_ing, inv_ings)
        end
    end)

    -- 实际挂到 HUD 上的是 MouseFoodCrafting，它已经拷贝过基类方法，
    -- 上面的 ClassRegistry 遍历应该已经覆盖；这里再直接兜一层，防止顺序意外
    PatchField("widgets/mousefoodcrafting", "_UpdateFoodStats", function(_UpdateFoodStats)
        return function(self, ingdata, num_ing, inv_ings)
            if self.knownfoods ~= nil and self._cookerName ~= nil then
                self.knownfoods._cookerName = self._cookerName
            end
            if num_ing > 0 and num_ing >= GetCookerCapacity(self._cooker) then
                num_ing = 4
            end
            return _UpdateFoodStats(self, ingdata, num_ing, inv_ings)
        end
    end)

    if patched then
        print("[better_warly] Craft Pot 兼容已应用：便携锅按真实格数判定装满")
    end
end

AddGamePostInit(function()
    -- 兼容层只是锦上添花，出任何问题都不能让整个 mod 被禁用
    local ok, err = pcall(function()
        PatchKnownFoods()
        PatchFoodCrafting()
    end)
    if not ok then
        print("[better_warly] Craft Pot 兼容未生效："..tostring(err))
    end
end)
