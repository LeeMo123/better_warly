
-----------------------------------------------------------------------
-- 蓝带鱼增加防电
AddPrefabPostInit("buff_moistureimmunity", function(inst)
    if not TheWorld.ismastersim then
        --Not meant for client!
        inst:DoTaskInTime(0, inst.Remove)
        return inst
    end
    local debuff = inst.components.debuff
    if debuff then
        local _onattachedfn = debuff.onattachedfn
        debuff.onattachedfn = function (inst, target)
            _onattachedfn(inst, target)
                
            target:AddTag("isinsulated")
        end

        local _ondetachedfn = debuff.ondetachedfn
        debuff.ondetachedfn = function (inst, target)
            _ondetachedfn(inst, target)

            target:RemoveTag("isinsulated")
        end
    end
end)

-----------------------------------------------------------------------
-- 部分食物属性重写

local foods = require ("preparedfoods")
local warly_foods = require("preparedfoods_warly")

-- 蒸树枝
-- foods.beefalofeed.test = function(cooker, names, tags) return names.twigs and names.twigs >= 3 end

-- 蓬松土豆
warly_foods.potatosouffle.hunger = 60
warly_foods.potatosouffle.health = 37.5
warly_foods.potatosouffle.sanity = 37.5

local _oneatenfn = warly_foods.nightmarepie.oneatenfn
warly_foods.nightmarepie.oneatenfn = function(inst, eater)
    if eater:HasTag("player") then
        _oneatenfn(inst, eater)
    else
        -- 非玩家生物触发减伤效果
        if eater.components.health ~= nil then
            eater.components.health:DoDelta(-300 - math.random(1, 300))
        end
    end
end

-- 水果派
warly_foods.freshfruitcrepes.test = function(cooker, names, tags) return tags.fruit and tags.fruit >= 1 and names.butter and names.honey end

-- 怪物鞑靼
warly_foods.monstertartare.oneatenfn = function(inst, eater)
    if eater.components.werebeast ~= nil then
        eater.components.werebeast:TriggerDelta(4)
    end
end

-----------------------------------------------------------------------
-- 3格便携烹饪锅：配方兼容调整
--
-- 下面这些原版料理的判定条件刚好需要 4 份（或等效数值）食材才凑得满，
-- 便携锅只剩 3 个料理格时无论怎么放都做不出来，等于废掉了这些菜谱。
-- 开启「便携锅 3 格」配置时，直接把判定放宽到 3 格能凑出的上限。

if TUNING.WARLY_CHANGE.change_slot_portable_cook_pot == 3 then
    -- 辣椒酱 hotchili（preparedfoods.lua:425）
    -- 效果：2 份肉 + 1 份蔬菜即可
    foods.hotchili.test = function(cooker, names, tags)
        return tags.meat and tags.veggie and tags.meat >= 1.5 and tags.veggie >= 1
    end

    -- 蔬菜鸡尾酒 vegstinger（preparedfoods.lua:522）
    -- 效果：芦笋 + 番茄 + 冰，或任意 2 蔬菜 + 1 冰冻
    foods.vegstinger.test = function(cooker, names, tags)
        return (names.asparagus or names.asparagus_cooked or names.tomato or names.tomato_cooked)
            and tags.veggie and tags.veggie >= 2
            and tags.frozen
            and not tags.meat and not tags.inedible and not tags.egg
    end

    -- 藤壶意面 barnaclinguine（preparedfoods.lua:745）
    -- 效果：2 藤壶 + 1 蔬菜即可
    foods.barnaclinguine.test = function(cooker, names, tags)
        return ((names.barnacle or 0) + (names.barnacle_cooked or 0) >= 2)
            and tags.veggie and tags.veggie >= 1
    end

    -- 牛肉绿叶菜 meatysalad（preparedfoods.lua:832）
    -- 效果：植物肉 + 2 蔬菜即可
    foods.meatysalad.test = function(cooker, names, tags)
        return (names.plantmeat or names.plantmeat_cooked)
            and tags.veggie and tags.veggie >= 2
    end

    -- 培根煎蛋 baconeggs
    -- 效果：植物肉 + 2 蔬菜即可
    foods.baconeggs.test = function(cooker, names, tags)
        return tags.egg and tags.egg > 1 and tags.meat and tags.meat >= 1 and not tags.veggie
    end

    -- 蘑菇蛋糕 shroomcake（preparedfoods.lua:850）
    -- 生的熟的都算，同一种放再多也只算一种
    local shroom_kinds = { "red_cap", "green_cap", "blue_cap", "moon_cap" }
    foods.shroomcake.test = function(cooker, names, tags)
        local kinds = 0
        for _, cap in ipairs(shroom_kinds) do
            if (names[cap] or 0) + (names[cap .. "_cooked"] or 0) > 0 then
                kinds = kinds + 1
            end
        end
        return kinds >= 3
    end

    -- 果冻沙拉
    foods.leafymeatsouffle.test = function(cooker, names, tags)
        return ((names.plantmeat or 0) + (names.plantmeat_cooked or 0) >= 1 )
                and tags.sweetener and tags.sweetener >= 2
    end

    -- 芦笋冷汤 gazpacho
    -- 效果：1 芦笋 + 2 冰即可
    warly_foods.gazpacho.test = function(cooker, names, tags)
        return (names.asparagus or names.asparagus_cooked)
            and tags.frozen and tags.frozen >= 2
    end

    -- 恐怖国王饼  -- 噩梦燃料>=3个
    warly_foods.nightmarepie.test = function(cooker, names, tags) 
        return names.nightmarefuel and names.nightmarefuel >= 3 
    end

    -- 蓝带鱼排
    warly_foods.frogfishbowl.test = function(cooker, names, tags) 
        return (((names.froglegs and names.froglegs >= 2) or 
        (names.froglegs_cooked and names.froglegs_cooked >= 2) or 
        (names.froglegs and names.froglegs_cooked)) and tags.fish and tags.fish >= 0.5) or
        (((names.froglegs and names.froglegs >= 1) or 
        (names.froglegs_cooked and names.froglegs_cooked >= 1) or 
        (names.froglegs and names.froglegs_cooked)) and tags.fish and tags.fish >= 1.5)
        and not tags.inedible 
    end

    -- 骨头汤
    -- warly_foods.bonesoup.test = function(cooker, names, tags) 
    --     return names.boneshard and names.boneshard == 1 and (names.onion or names.onion_cooked) and (tags.inedible and tags.inedible < 3)
    -- end

end

