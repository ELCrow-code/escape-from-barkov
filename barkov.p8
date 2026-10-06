pico-8 cartridge // http://www.pico-8.com
version 42
__lua__
-- escape from barkov
-- by dominic gil (elcrow)
-- ======================================================
-- a silly escape from tarkov demake for pico-8.  v0.3
-- you are a good boy with a gun. loot crates and scav
-- cats, eat treats, and reach an extract before time's up.
-- ======================================================
--
-- == controls (gamepad / keyboard) ==
-- arrows ......... move (8 directions, slight inertia)
-- x (x/v) hold ... fire. while fire is held your aim is
--                  locked, so you can strafe.
-- o (z/c) tap .... loot the crate next to you, else reload
-- o (z/c) hold ... sprint while moving (uses stamina)
-- o hold still ... eat: dog food if badly hurt, else a treat
-- enter/p ........ pause menu: eat dog treat / dog food
--
-- == mouse + keyboard (desktop pico-8) ==
-- move the mouse = mouse aim. press x = back to pad aim.
-- left click fire, wasd move, shift sprint, r reload,
-- e loot crate, t eat treat, f eat dog food, h auto-eat
--
-- == sprite slots (redraw these in the sprite editor) ==
--  1,2  dog (player) walk frames, side view facing right
--  3,4  scav cat walk frames (facing right)
--  5 bullet   6 crosshair   7 dead scav cat
--  16 ammo box   17 dog treat   18 roubles   19 bitcoin
--  20 gpu        21 dog food    22 golden bone
-- == map tiles + flags ==
--  flag 0 = solid (blocks walking)
--  flag 1 = blocks bullets and line of sight
--  flag 2 = lootable crate     flag 3 = extraction zone
--  32 grass  33 asphalt  34 floor  41 road line (no flags)
--  35 wall (0,1)   36 fence (0)   37 crate (0,1,2)
--  38 opened crate (0,1)   39 extract (3)   40 tree (0,1)
--  44 car wreck (0,1)
--  42 cat spawn marker   43 dog spawn marker
--     (markers turn into a nearby floor tile at runtime)
--
-- == code sections (in order) ==
--  config / weapons / loot / save / map / player /
--  bullets / cats / hud / raid / screens / main loop

-------------------------------------------------- config
-- all the tuning numbers. change one, press ctrl+r, play.
-- times are in frames: 30 frames = 1 second.
cfg={
 map_w=96, map_h=32,  -- raid map size in tiles
 raid_secs=600,       -- raid length (max 1000, see below)
 unlock_secs=60,      -- extracts open after this long
 extract_frames=90,   -- stand on an extract this long
 bag_slots=10,        -- backpack space
 bag_kg=20,           -- backpack weight limit
 bring={2,2,3},       -- item ids you take into each raid
 walk=1, run=1.7,     -- dog speed in pixels per frame
 inertia=.25,         -- 1=stops instantly, lower=slidier
 stamina_use=1.2,     -- per frame while sprinting
 stamina_regen=.5,    -- per frame while not sprinting
 tired_until=40,      -- out of stamina: rest until this
 tap_max=6,           -- o held this many frames = a tap
 eat_hold=20,         -- hold o (standing still) to eat
 cat_hp=20, cat_dmg=8,
 cat_sight=80,        -- pixels a cat can see
 cat_hearing=96,      -- pixels a cat hears gunshots
 cat_walk=.4, cat_chase=.6,
 cat_keep_away=40,    -- chasing cats stop this close
 cat_aim=.04,         -- cat aim wobble (1 = full circle)
 cat_bullet_speed=3,
 cat_forget=150,      -- frames before a cat gives up
 max_bullets=60,      -- caps keep the cpu happy
 max_particles=250,
 max_money=30000,     -- pico-8 numbers stop at 32767
 max_count=99,        -- most of one item in the stash
}
-- frames are counted in pico-8 numbers, which top out at
-- 32767 (about 18 minutes), so keep raids under 1000s.
cfg.raid_secs=min(cfg.raid_secs,1000)

-- sprite numbers (see the sprite map above)
spr_dog,spr_cat,spr_bullet,spr_aim,spr_dead_cat=1,3,5,6,7
-- map tiles the code reads or changes
tile_grass,tile_crate_open,tile_cat_spawn,tile_dog_spawn=32,38,42,43
-- tile flags. fget(tile,flag) asks the sprite editor's
-- flag buttons: "does this tile have flag n turned on?"
flag_solid,flag_bullet,flag_loot,flag_exit=0,1,2,3
-- sound effects (sfx editor slots)
snd={pistol=0,hit=1,hurt=2,pickup=3,reload=4,extract=5,
 empty=6,death=7,crate=8,shotgun=9,blip=10,meow=11,
 rifle=12,bark=13,crunch=14}
-- sound channels: one job per channel so sounds don't
-- cut each other off (pico-8 has 4 channels: 0-3)
ch_gun,ch_cat,ch_hit,ch_ui=0,1,2,3
compass=split"e,ne,n,nw,w,sw,s,se"

-------------------------------------------------- weapons
-- one row per gun. to add a gun, copy a row.
--  dmg=damage per pellet  rate=frames between shots
--  spread=random aim wobble (1=full circle)
--  mag=magazine size  reload=frames to reload
--  speed=bullet pixels per frame  pellets=bullets per shot
--  auto=keep firing while held  cost=price in 100r
--  snd=sound effect
guns={
 {name="pm pistol",dmg=7,rate=8,spread=.015,mag=8,reload=36,speed=5,pellets=1,auto=false,cost=0,snd=0},
 {name="mp-133",dmg=5,rate=24,spread=.06,mag=6,reload=75,speed=4,pellets=6,auto=false,cost=50,snd=9},
 {name="ak-74",dmg=6,rate=4,spread=.025,mag=30,reload=60,speed=6,pellets=1,auto=true,cost=90,snd=12},
}

-------------------------------------------------- loot
-- one row per item. the row number is the item's id.
--  icon=sprite  kg=weight  slots=backpack space
--  value=sell price, cost=doghouse price (both in 100r)
--  heal=hp restored  eat_time=frames to eat it
-- ammo (id 1) is used on pickup: +2 magazines.
items={
 {name="ammo",icon=16,kg=0,slots=0,value=0},
 {name="dog treat",icon=17,kg=0,slots=1,value=2,cost=3,heal=20,eat_time=10},
 {name="dog food",icon=21,kg=3,slots=2,value=5,cost=8,heal=60,eat_time=60},
 {name="roubles",icon=18,kg=0,slots=1,value=10},
 {name="bitcoin",icon=19,kg=1,slots=1,value=40},
 {name="gpu",icon=20,kg=4,slots=2,value=80},
 {name="golden bone",icon=22,kg=1,slots=1,value=60},
}
it_ammo,it_treat,it_food,it_first_valuable=1,2,3,4
-- drop chances, added up: ammo 30%, treat 18%, food 10%,
-- roubles 20%, bitcoin 12%, gpu 6%, golden bone 4%
loot_odds={.3,.48,.58,.78,.9,.96,1}

-- pick a random item id using loot_odds
function roll_loot()
 local r=rnd()
 for id=1,#loot_odds do
  if r<loot_odds[id] then return id end
 end
 return it_ammo
end

function spawn_drop(x,y,id)
 add(drops,{x=x,y=y,id=id or roll_loot()})
end

-- add up one field ("kg" or "slots") over the backpack
function bag_total(field)
 local sum=0
 for id in all(bag) do sum=sum+items[id][field] end
 return sum
end

function bag_has_room(id)
 local it=items[id]
 return bag_total("slots")+it.slots<=cfg.bag_slots
    and bag_total("kg")+it.kg<=cfg.bag_kg
end

-- try to pick up a drop. returns true if it was taken.
function pick_up(d)
 local it=items[d.id]
 if d.id==it_ammo then
  player.ammo=min(player.ammo+gun.mag*2,999)
 elseif bag_has_room(d.id) then
  add(bag,d.id)
 else
  say("bag full!")
  return false
 end
 say("+"..it.name)
 sfx(snd.pickup,ch_ui)
 return true
end

-- start eating item id (it_treat or it_food). the hp
-- arrives when the eating timer runs out (update_player)
function start_eating(id)
 if player.eat_timer>0 or player.reload_timer>0 then return end
 if player.hp>=100 then say("not hungry") return end
 -- del() removes one copy and returns it (nil if none)
 if del(bag,id) then
  player.eat_timer,player.eating=items[id].eat_time,id
  sfx(snd.crunch,ch_ui)
 else
  say("no "..items[id].name.."!")
 end
end

-- eat dog food when badly hurt, otherwise a treat
function auto_eat()
 local id=it_treat
 if player.hp<=50 and count(bag,it_food)>0 then id=it_food end
 if count(bag,id)==0 then id=it_treat+it_food-id end
 start_eating(id)
end

-------------------------------------------------- save
-- cartdata() opens a save file of 64 numbers (slots 0-63)
-- that survives restarts. dget(n) reads slot n, dset(n,v)
-- writes it. our layout:
--  0 roubles   1-7 item counts   12,13 guns owned (1/0)
--  62 save version: if it doesn't match, the save resets
save_version=2

-- whole number between 0 and hi (stops broken saves)
function clamp_int(v,hi)
 return mid(0,flr(v),hi)
end

function load_stash()
 cartdata("dgil_barkov") -- only allowed once per run
 if dget(62)~=save_version then
  for i=0,63 do dset(i,0) end
  dset(62,save_version)
  dset(it_treat,3) -- starter food
  dset(it_food,1)
 end
 roubles=clamp_int(dget(0),cfg.max_money)
 stash,owned={},{}
 for id=1,#items do stash[id]=clamp_int(dget(id),cfg.max_count) end
 for g=1,#guns do owned[g]=g==1 or dget(10+g)==1 end
end

function save_stash()
 roubles=clamp_int(roubles,cfg.max_money)
 dset(0,roubles)
 for id=1,#items do
  stash[id]=clamp_int(stash[id],cfg.max_count)
  dset(id,stash[id])
 end
 for g=2,#guns do dset(10+g,owned[g] and 1 or 0) end
end

-- money is stored in hundreds: 52 -> "5200r"
function rub_text(n)
 return n>0 and n.."00r" or "0r"
end

-------------------------------------------------- map
-- is the pixel x,y blocked? flag defaults to flag_solid.
-- outside the map counts as solid, so nothing escapes.
function solid(x,y,flag)
 if x<0 or y<0 or x>=cfg.map_w*8 or y>=cfg.map_h*8 then return true end
 -- mget(tx,ty) = tile number at tile coords (8px each)
 return fget(mget(x/8,y/8),flag or flag_solid)
end

-- does a 6x6 box centred on x,y touch a solid tile?
function box_blocked(x,y)
 return solid(x-3,y-3) or solid(x+2,y-3)
     or solid(x-3,y+2) or solid(x+2,y+2)
end

-- move a dog or cat, sliding along walls.
-- returns true if a wall got in the way.
function move_actor(a,dx,dy)
 local blocked=false
 if box_blocked(a.x+dx,a.y) then blocked=true else a.x=a.x+dx end
 if box_blocked(a.x,a.y+dy) then blocked=true else a.y=a.y+dy end
 return blocked
end

-- distance between two points. divides by 16 first so
-- dx*dx can't overflow pico-8's 32767 number limit.
function dist(x1,y1,x2,y2)
 local dx,dy=(x2-x1)/16,(y2-y1)/16
 return sqrt(dx*dx+dy*dy)*16
end

-- can x1,y1 see x2,y2? checks every 4 pixels for a tile
-- with flag_bullet (walls, trees, cars, crates).
function line_of_sight(x1,y1,x2,y2)
 local steps=flr(dist(x1,y1,x2,y2)/4)
 for i=1,steps do
  if solid(x1+(x2-x1)*i/steps,y1+(y2-y1)*i/steps,flag_bullet) then return false end
 end
 return true
end

-- a spawn marker becomes the tile to its right (or left,
-- or grass) so nobody spawns inside a wall
function floor_for_marker(tx,ty)
 for t in all({mget(tx+1,ty),mget(tx-1,ty)}) do
  if t>0 and t~=tile_cat_spawn and t~=tile_dog_spawn and not fget(t,flag_solid) then return t end
 end
 return tile_grass
end

function load_map()
 -- reload(dest,src,len) copies bytes from the cart file
 -- back into memory. 0x2000 is the map, so this undoes
 -- opened crates and used spawn markers from last raid.
 reload(0x2000,0x2000,0x1000)
 exits,cats={},{}
 local dog_spawns={}
 for ty=0,cfg.map_h-1 do
  for tx=0,cfg.map_w-1 do
   local tile,px,py=mget(tx,ty),tx*8+4,ty*8+4
   if tile==tile_dog_spawn or tile==tile_cat_spawn then
    mset(tx,ty,floor_for_marker(tx,ty)) -- mset = change a tile
    if tile==tile_dog_spawn then add(dog_spawns,{px,py}) else add_cat(px,py) end
   elseif fget(tile,flag_exit) then
    add(exits,{px,py})
   end
  end
 end
 -- rnd(table) returns a random entry (nil if empty)
 local spawn=rnd(dog_spawns) or {64,64}
 player.x,player.y=spawn[1],spawn[2]
end

function extracts_open()
 return raid_timer<=(cfg.raid_secs-cfg.unlock_secs)*30
end

-------------------------------------------------- player
-- the dog. one table holds everything about it.
function new_raid()
 gun=guns[gun_pick]
 player={
  x=0,y=0,vx=0,vy=0,  -- position, velocity
  aim=0,              -- angle: 0=right .25=up .5=left
  hp=100,stamina=100,tired=false,
  hold=0,             -- frames the o button has been held
  cooldown=0,         -- frames until the gun can fire
  reload_timer=0,eat_timer=0,eating=it_treat,
  hurt_flash=0,muzzle_flash=0,
  mag=gun.mag,ammo=gun.mag*3,
  fire_was_held=true, -- no shot if x is still held from the menu
 }
 bag,bullets,drops,particles,bodies={},{},{},{},{}
 -- bring food from the stash. your gear is "at risk"
 -- until you extract (quitting mid-raid loses it)
 for id in all(cfg.bring) do
  if stash[id]>0 then
   stash[id]=stash[id]-1
   add(bag,id)
  end
 end
 if gun_pick>1 then owned[gun_pick]=false end
 save_stash()
 load_map()
 raid_timer=cfg.raid_secs*30
 extract_timer,kills,shake,freeze=0,0,0,0
 cam_x,cam_y=player.x-64,player.y-64
 menuitem(1,"eat dog treat",function() start_eating(it_treat) end)
 menuitem(2,"eat dog food",function() start_eating(it_food) end)
 sfx(snd.bark,ch_ui) -- woof!
 mode="raid"
end

-- is a keyboard key held? (desktop only, mouse mode only)
-- stat(28,code) reads raw keys by sdl scancode:
-- 4=a 7=d 22=s 26=w 225=left shift
function key_held(code)
 return mouse_aim and stat(28,code)
end

function start_reload()
 if player.reload_timer==0 and player.eat_timer==0
 and player.mag<gun.mag and player.ammo>0 then
  player.reload_timer=gun.reload
  sfx(snd.reload,ch_ui)
 end
end

-- o button tap: open a crate next to the dog, else reload
function use_button()
 if player.eat_timer>0 then return end
 for o in all({{-6,0},{6,0},{0,-6},{0,6}}) do
  local tx,ty=(player.x+o[1])/8,(player.y+o[2])/8
  if fget(mget(tx,ty),flag_loot) then
   mset(tx,ty,tile_crate_open)
   say("searching...")
   sfx(snd.crate,ch_ui)
   for i=0,rnd(2) do spawn_drop(player.x+rnd(8)-4,player.y+rnd(8)-4) end
   return
  end
 end
 start_reload()
end

function update_player()
 -- 1. read the d-pad (or wasd) into a direction
 local ix,iy=0,0
 if btn(0) or key_held(4) then ix=-1 end
 if btn(1) or key_held(7) then ix=1 end
 if btn(2) or key_held(26) then iy=-1 end
 if btn(3) or key_held(22) then iy=1 end
 local moving=ix~=0 or iy~=0
 -- diagonals: scale by .71 (1/sqrt(2)) so they aren't faster
 if ix~=0 and iy~=0 then ix,iy=ix*.71,iy*.71 end

 -- 2. o button: tap=loot/reload, hold+move=sprint,
 --    hold while standing still=eat
 if btn(4) then
  player.hold=player.hold+1
  if player.hold==cfg.eat_hold and not moving then auto_eat() end
 else
  if player.hold>0 and player.hold<=cfg.tap_max then use_button() end
  player.hold=0
 end
 -- keyboard shortcuts (key_pressed is read in _update)
 if key_pressed=="r" then start_reload() end
 if key_pressed=="e" then use_button() end
 if key_pressed=="h" then auto_eat() end
 if key_pressed=="t" then start_eating(it_treat) end
 if key_pressed=="f" then start_eating(it_food) end

 -- 3. eating: slow, can't sprint/shoot/reload, crumbs fly
 if player.eat_timer>0 then
  player.eat_timer=player.eat_timer-1
  add_particle(player.x+2,player.y,rnd()-.5,-.6,8,4)
  if player.eat_timer==0 then
   local hp=items[player.eating].heal
   player.hp=min(100,player.hp+hp)
   say(player.eating==it_treat and "nom nom! +"..hp.." hp" or "+"..hp.." hp dog food")
   sfx(snd.bark,ch_ui)
  end
 end

 -- 4. stamina
 local running=moving and (player.hold>cfg.tap_max or key_held(225))
  and not player.tired and player.eat_timer==0
 if running then
  player.stamina=player.stamina-cfg.stamina_use
  if player.stamina<=0 then player.tired=true end
 else
  player.stamina=min(100,player.stamina+cfg.stamina_regen)
  if player.stamina>cfg.tired_until then player.tired=false end
 end

 -- 5. move: velocity eases toward the target speed
 local speed=running and cfg.run or cfg.walk
 if player.eat_timer>0 then speed=speed/2 end
 player.vx=player.vx+(ix*speed-player.vx)*cfg.inertia
 player.vy=player.vy+(iy*speed-player.vy)*cfg.inertia
 move_actor(player,player.vx,player.vy)

 -- 6. aim. stat(34) = mouse buttons, bit 1 = left click.
 --    stat(32),stat(33) = mouse x,y on screen.
 local firing=btn(5) or (mouse_aim and band(stat(34),1)>0)
 if mouse_aim then
  local dx,dy=stat(32)+cam_x-player.x,stat(33)+cam_y-player.y
  -- skip when the cursor is right on the dog (no angle)
  if abs(dx)+abs(dy)>2 then player.aim=atan2(dx,dy) end
 elseif moving and not firing then
  player.aim=atan2(ix,iy) -- holding fire locks the aim
 end

 -- 7. reload / shoot
 player.cooldown=max(player.cooldown-1,0)
 if player.reload_timer>0 then
  player.reload_timer=player.reload_timer-1
  if player.reload_timer==0 then
   local n=min(gun.mag-player.mag,player.ammo)
   player.mag=player.mag+n
   player.ammo=player.ammo-n
  end
 elseif firing and player.cooldown==0 and player.eat_timer==0
 and (gun.auto or not player.fire_was_held) then
  if player.mag>0 then
   player.mag=player.mag-1
   player.cooldown=gun.rate
   player.muzzle_flash=2
   gunshot=true -- cats nearby hear this
   for i=1,gun.pellets do
    local wobble=(rnd(2)-1)*gun.spread*(running and 3 or 1)
    fire_bullet(player.x,player.y,player.aim+wobble,false,gun.dmg,gun.speed)
   end
   -- recoil pushes the dog back a little
   player.vx=player.vx-cos(player.aim)*.4
   player.vy=player.vy-sin(player.aim)*.4
   add_shake(gun.pellets/3+1)
   sfx(gun.snd,ch_gun)
  else
   start_reload()
   if player.reload_timer==0 then sfx(snd.empty,ch_gun) end
  end
 end
 player.fire_was_held=firing

 -- 8. extraction: stand on an extract tile while open
 if fget(mget(player.x/8,player.y/8),flag_exit) and extracts_open() then
  extract_timer=extract_timer+1
  if extract_timer>=cfg.extract_frames then
   end_raid(true,"extracted!","good boy!")
  end
 else
  extract_timer=0
 end
end

function hurt_player(b)
 if mode~="raid" then return end -- already extracted/dead
 player.hp=player.hp-b.dmg
 player.hurt_flash,freeze=6,2 -- freeze = tiny hit-pause
 add_shake(4)
 blood(player.x,player.y,b.dx,b.dy,6)
 sfx(snd.hurt,ch_hit)
 if player.hp<=0 then end_raid(false,"killed in action","bad dog!") end
end

-------------------------------------------------- bullets
-- bullets and particles. from_cat = who fired it.
function fire_bullet(x,y,angle,from_cat,dmg,speed)
 if #bullets>=cfg.max_bullets then return end
 local bx,by=x+cos(angle)*5,y+sin(angle)*5
 -- muzzle inside a wall (hugging it): no bullet, so
 -- shots can't pass through walls
 if solid(bx,by,flag_bullet) then spark(bx,by) return end
 add(bullets,{x=bx,y=by,dx=cos(angle)*speed,dy=sin(angle)*speed,
  from_cat=from_cat,dmg=dmg,life=40})
end

function update_bullets()
 -- loop backwards: deleting entry i then only shifts
 -- entries we've already handled
 for i=#bullets,1,-1 do
  local b=bullets[i]
  b.x=b.x+b.dx
  b.y=b.y+b.dy
  b.life=b.life-1
  -- check the new spot and halfway back (no tunnelling)
  local gone=b.life<0 or solid(b.x,b.y,flag_bullet)
   or solid(b.x-b.dx/2,b.y-b.dy/2,flag_bullet)
  if gone then
   spark(b.x,b.y)
  elseif b.from_cat then
   if dist(b.x,b.y,player.x,player.y)<4 then
    gone=true
    hurt_player(b)
   end
  else
   for c in all(cats) do
    if dist(b.x,b.y,c.x,c.y)<5 then
     gone=true
     hurt_cat(c,b)
     break -- stop looping: hurt_cat may delete c
    end
   end
  end
  if gone then deli(bullets,i) end -- deli = delete by index
 end
end

function add_particle(x,y,dx,dy,life,col)
 if #particles<cfg.max_particles then
  add(particles,{x=x,y=y,dx=dx,dy=dy,life=life,col=col})
 end
end

function spark(x,y)
 add_particle(x,y,0,0,3,10)
end

function blood(x,y,dx,dy,n)
 for i=1,n do
  add_particle(x,y,dx*.3+rnd(2)-1,dy*.3+rnd(2)-1,90+rnd(90),rnd()<.6 and 8 or 2)
 end
end

function update_particles()
 for i=#particles,1,-1 do
  local q=particles[i]
  q.x=q.x+q.dx
  q.y=q.y+q.dy
  q.dx=q.dx*.8 -- friction: slows to a stop (blood stays)
  q.dy=q.dy*.8
  q.life=q.life-1
  if q.life<0 then deli(particles,i) end
 end
end

function add_shake(n)
 shake=min(shake+n,8)
end

-------------------------------------------------- cats
-- scav cats. state is "patrol" (wander) or "chase"
-- (seen or heard you: run at your last known spot and
-- shoot). they give up after cfg.cat_forget frames.
function add_cat(x,y)
 add(cats,{x=x,y=y,hp=cfg.cat_hp,state="patrol",
  timer=0,dx=0,dy=0,cooldown=0,flash=0,lost=0,
  goal_x=x,goal_y=y,flip=false})
end

function update_cats()
 for c in all(cats) do -- nothing is deleted here
  local d=dist(c.x,c.y,player.x,player.y)
  local sees=d<cfg.cat_sight and line_of_sight(c.x,c.y,player.x,player.y)
  c.timer=c.timer-1
  c.cooldown=c.cooldown-1
  c.flash=max(c.flash-1,0)
  -- gunshots wake up cats within hearing range
  if gunshot and d<cfg.cat_hearing and c.state=="patrol" then
   c.state,c.goal_x,c.goal_y,c.lost,c.cooldown="chase",player.x,player.y,60,30
  end
  if sees then
   if c.state=="patrol" then
    c.state,c.cooldown="chase",20 -- short reaction time
    sfx(snd.meow,ch_cat)
   end
   c.lost,c.goal_x,c.goal_y=0,player.x,player.y
  else
   c.lost=c.lost+1
  end
  if c.state=="patrol" then
   -- pick a new random direction (or stand still) now and then
   if c.timer<=0 then
    local a=rnd()
    c.timer=30+rnd(90)
    c.dx,c.dy=cos(a)*cfg.cat_walk,sin(a)*cfg.cat_walk
    if rnd()<.4 then c.dx,c.dy=0,0 end
   end
   if move_actor(c,c.dx,c.dy) then c.timer=0 end
  else
   local a=atan2(c.goal_x-c.x,c.goal_y-c.y)
   if d>cfg.cat_keep_away or not sees then
    move_actor(c,cos(a)*cfg.cat_chase,sin(a)*cfg.cat_chase)
   end
   if sees and c.cooldown<=0 then
    c.cooldown=25+rnd(35)
    fire_bullet(c.x,c.y,a+rnd(cfg.cat_aim*2)-cfg.cat_aim,true,cfg.cat_dmg,cfg.cat_bullet_speed)
    sfx(snd.pistol,ch_cat)
   end
   if c.lost>cfg.cat_forget then c.state="patrol" end
  end
  -- face the dog when chasing, else the walk direction
  c.flip=(c.state=="chase" and player.x or c.x+c.dx)<c.x
 end
end

function hurt_cat(c,b)
 c.hp=c.hp-b.dmg
 c.flash,c.state,c.lost,c.goal_x,c.goal_y=4,"chase",0,player.x,player.y
 blood(c.x,c.y,b.dx,b.dy,5)
 sfx(snd.hit,ch_hit)
 if c.hp<=0 then
  del(cats,c)
  kills=kills+1
  add_shake(3)
  add(bodies,{x=c.x,y=c.y,flip=c.flip})
  blood(c.x,c.y,0,0,15)
  spawn_drop(c.x,c.y)
  if rnd()<.5 then spawn_drop(c.x+3,c.y+2,it_ammo) end
 end
end

-------------------------------------------------- hud
-- print with a black shadow so text reads on any tile
function pr(text,x,y,col)
 print(text,x+1,y+1,0)
 print(text,x,y,col)
end

-- show a message for 2 seconds
function say(text)
 msg,msg_timer=text,60
end

-- frames -> "m:ss"
function time_text(frames)
 local secs=flr(frames/30)
 return flr(secs/60)..":"..sub("0"..secs%60,-2)
end

-- a bar w pixels wide, filled to fraction v (0-1)
function bar(x,y,w,v,col)
 rectfill(x,y,x+w,y+2,1)
 if v>0 then rectfill(x,y,x+w*min(v,1),y+2,col) end
end

function draw_hud()
 -- top bar: hp, stamina, compass, raid timer
 rectfill(0,0,127,8,0)
 print("hp",1,2,8)
 bar(10,3,30,player.hp/100,player.hp<35 and 8 or 11)
 print("st",44,2,12)
 bar(53,3,20,player.stamina/100,player.tired and 9 or 12)
 print(compass[flr(player.aim*8+.5)%8+1],80,2,6)
 print(time_text(raid_timer),108,2,raid_timer<1800 and 8 or 7)
 -- bottom bar: gun, ammo, treats, dog food
 rectfill(0,119,127,127,0)
 print(gun.name,1,121,6)
 if player.reload_timer>0 then
  bar(40,122,18,1-player.reload_timer/gun.reload,10)
 else
  print(player.mag.."/"..player.ammo,40,121,player.mag==0 and 8 or 10)
 end
 spr(items[it_treat].icon,62,119) print(count(bag,it_treat),71,121,15)
 spr(items[it_food].icon,76,119) print(count(bag,it_food),85,121,15)
 pr(bag_total("slots").."/"..cfg.bag_slots.." "..bag_total("kg").."kg",88,11,13)

 -- nearest extract: a dot pointing at it + distance
 local best,best_d=nil,9999
 for e in all(exits) do
  local d=dist(player.x,player.y,e[1],e[2])
  if d<best_d then best,best_d=e,d end
 end
 if best then
  local open=extracts_open()
  local col=open and 11 or 5
  if best_d>40 then
   local a=atan2(best[1]-player.x,best[2]-player.y)
   circfill(player.x-cam_x+cos(a)*36,player.y-cam_y+sin(a)*36,2,col)
  end
  local unlock_in=raid_timer-(cfg.raid_secs-cfg.unlock_secs)*30
  pr(open and "exit "..flr(best_d/8).."m" or "exits open in "..time_text(unlock_in),1,11,col)
 end
 if player.eat_timer>0 then
  pr("eating...",46,52,10)
  bar(44,60,40,1-player.eat_timer/items[player.eating].eat_time,10)
 end
 if extract_timer>0 then
  pr("extracting",44,52,11)
  bar(44,60,40,extract_timer/cfg.extract_frames,11)
 end
 if msg_timer>0 then pr(msg,64-#msg*2,108,7) end
 if player.hurt_flash>0 then rect(0,0,127,127,8) end
end

-------------------------------------------------- raid
-- the main game screen: update order matters. after each
-- step we stop if the raid ended (extracted or died).
function update_raid()
 if freeze>0 then freeze=freeze-1 return end
 raid_timer=raid_timer-1
 gunshot=false
 update_player()
 if mode~="raid" then return end
 update_cats()
 update_bullets()
 if mode~="raid" then return end
 for i=#drops,1,-1 do
  if dist(drops[i].x,drops[i].y,player.x,player.y)<6 and pick_up(drops[i]) then
   deli(drops,i)
  end
 end
 update_particles()
 -- camera eases toward the dog, looking ahead of the aim
 local tx=mid(0,player.x-64+cos(player.aim)*16,cfg.map_w*8-128)
 local ty=mid(0,player.y-64+sin(player.aim)*16,cfg.map_h*8-128)
 cam_x=cam_x+(tx-cam_x)*.15
 cam_y=cam_y+(ty-cam_y)*.15
 shake=shake*.8
 player.hurt_flash=max(player.hurt_flash-1,0)
 player.muzzle_flash=max(player.muzzle_flash-1,0)
 if raid_timer<=0 then end_raid(false,"missing in action","lost dog...") end
end

function draw_raid()
 cls()
 local sx,sy=cam_x+rnd(shake)-shake/2,cam_y+rnd(shake)-shake/2
 camera(sx,sy) -- camera() shifts everything drawn after it
 -- only draw the 17x17 tiles that are on screen
 local tx,ty=flr(sx/8),flr(sy/8)
 map(tx,ty,tx*8,ty*8,17,17)
 local frame=flr(t()*6)%2 -- walk animation: 0 or 1
 for b in all(bodies) do spr(spr_dead_cat,b.x-4,b.y-4,1,1,b.flip) end
 for q in all(particles) do pset(q.x,q.y,q.col) end
 for d in all(drops) do spr(items[d.id].icon,d.x-4,d.y-4+sin(t()+d.x/16)) end
 for c in all(cats) do
  -- pal(a,b) recolours a as b: white flash when hit
  if c.flash>0 then for col=1,15 do pal(col,7) end end
  spr(spr_cat+((c.dx~=0 or c.state=="chase") and frame or 0),c.x-4,c.y-4,1,1,c.flip)
  pal()
 end
 if player.hurt_flash>0 then for col=1,15 do pal(col,8) end end
 local walking=abs(player.vx)+abs(player.vy)>.3
 spr(spr_dog+(walking and frame or 0),player.x-4,player.y-4,1,1,cos(player.aim)<0)
 pal()
 local gx,gy=player.x+cos(player.aim)*6,player.y+sin(player.aim)*6
 line(player.x,player.y,gx,gy,5) -- the gun barrel
 if player.muzzle_flash>0 then
  circfill(gx,gy,player.muzzle_flash+1,10)
  circfill(gx,gy,player.muzzle_flash-1,7)
 end
 for b in all(bullets) do
  pal(10,b.from_cat and 8 or 10) -- cat bullets are red
  spr(spr_bullet,b.x-4,b.y-4)
 end
 pal()
 if mouse_aim then
  spr(spr_aim,stat(32)+cam_x-4,stat(33)+cam_y-4)
 else
  spr(spr_aim,player.x+cos(player.aim)*24-4,player.y+sin(player.aim)*24-4)
 end
 camera()
 draw_hud()
end

-- runs once when a raid ends
function end_raid(won,title,joke)
 if mode~="raid" then return end
 raid_won,end_title,end_joke=won,title,joke
 end_timer,loot_value,msg_timer=0,0,0
 for id in all(bag) do loot_value=loot_value+items[id].value end
 if won then
  -- loot only reaches the stash when you extract
  for id in all(bag) do stash[id]=stash[id]+1 end
  owned[gun_pick]=true
  sfx(snd.extract,ch_ui)
  mode="extracted"
 else
  -- backpack and gun are lost (the pistol is always free)
  gun_pick=1
  sfx(snd.death,ch_ui)
  mode="dead"
 end
 menuitem(1) -- remove the pause menu items
 menuitem(2)
 save_stash()
end

-------------------------------------------------- screens
-- extracted / dead screen
function update_end()
 end_timer=end_timer+1
 if end_timer>30 and (btnp(4) or btnp(5)) then mode="doghouse" end
end

function draw_end()
 cls(raid_won and 1 or 2)
 pr(end_title,64-#end_title*2,26,raid_won and 11 or 8)
 pr(end_joke,64-#end_joke*2,36,raid_won and 10 or 14)
 pr("kills: "..kills,40,46,7)
 pr((raid_won and "loot secured: " or "loot lost: ")..rub_text(loot_value),24,56,raid_won and 10 or 6)
 for i=1,#bag do spr(items[bag[i]].icon,i*10+14,66) end
 if not raid_won and gun.cost>0 then pr(gun.name.." lost",40,80,8) end
 if end_timer>30 then pr("press z/x",46,104,6) end
end

function update_title()
 if btnp(4) or btnp(5) then
  mode="doghouse"
  sfx(snd.bark,ch_ui)
 end
end

function draw_title()
 cls()
 for i=0,48 do pset((i*37+t()*8)%128,(i*53+t()*30)%128,1) end
 rect(14,8,113,32,9)
 pr("escape from",42,13,6)
 pr("b a r k o v",42,22,9)
 -- sspr draws part of the sprite sheet scaled: the dog x4
 sspr(8+flr(t()*4)%2*8,0,8,8,48,38,32,32)
 pr("a ruff pico-8 demake",24,76,13)
 pr("stash: "..rub_text(roubles),34,88,10)
 if t()%1<.6 then pr("press z/x",46,104,7) end
end

-- the doghouse (hideout). menu_pick: 1 start raid,
-- 2 gun, 3 buy treat, 4 buy dog food, 5 sell valuables
function update_doghouse()
 if btnp(2) then menu_pick=menu_pick-1 sfx(snd.blip,ch_ui) end
 if btnp(3) then menu_pick=menu_pick+1 sfx(snd.blip,ch_ui) end
 menu_pick=(menu_pick-1)%5+1 -- wrap around 1..5
 if menu_pick==2 then
  if btnp(0) then gun_pick=(gun_pick-2)%#guns+1 end
  if btnp(1) then gun_pick=gun_pick%#guns+1 end
 end
 if not (btnp(4) or btnp(5)) then return end
 local g=guns[gun_pick]
 if menu_pick==1 then
  if owned[gun_pick] then new_raid() else say("buy this gun first") end
  return
 elseif menu_pick==2 then
  if owned[gun_pick] then
   say("already owned")
  elseif roubles>=g.cost then
   roubles=roubles-g.cost
   owned[gun_pick]=true
   sfx(snd.extract,ch_ui)
  else
   say("not enough roubles")
  end
 elseif menu_pick<5 then
  local id=menu_pick-1 -- 3 -> treat, 4 -> dog food
  if stash[id]>=cfg.max_count then
   say("stash full")
  elseif roubles>=items[id].cost then
   roubles=roubles-items[id].cost
   stash[id]=stash[id]+1
   sfx(snd.pickup,ch_ui)
  else
   say("not enough roubles")
  end
 else
  local total=0
  for id=it_first_valuable,#items do
   total=total+stash[id]*items[id].value
   stash[id]=0
  end
  roubles=roubles+total
  say(total>0 and "sold for "..rub_text(total) or "nothing to sell")
  sfx(snd.pickup,ch_ui)
 end
 save_stash()
end

function draw_doghouse()
 cls(1)
 pr("the doghouse",4,4,9)
 local cash=rub_text(roubles)
 pr(cash,124-#cash*4,4,10)
 -- stash in two columns
 for id=2,#items do
  local x,y=2+(id%2)*58,flr(id/2)*10+4
  spr(items[id].icon,x,y)
  print(items[id].name.." "..stash[id],x+10,y+2,7)
 end
 local g=guns[gun_pick]
 pr("dmg "..g.dmg.."x"..g.pellets.."  mag "..g.mag.."  rate "..flr(30/g.rate).."/s",4,48,6)
 local options={
  "start raid",
  "< "..g.name.." > "..(owned[gun_pick] and "owned" or "buy "..rub_text(g.cost)),
  "buy dog treat "..rub_text(items[it_treat].cost),
  "buy dog food "..rub_text(items[it_food].cost),
  "sell valuables"}
 for i=1,5 do
  pr((i==menu_pick and "> " or "  ")..options[i],4,52+i*9,i==menu_pick and 7 or 13)
 end
 pr("brings 2 treats + 1 dog food",4,112,13)
 if msg_timer>0 then pr(msg,4,120,8) end
end

-------------------------------------------------- main loop
-- pico-8 calls _init once, then _update and _draw 30
-- times a second. "mode" picks which screen runs.
function _init()
 -- poke writes a byte into pico-8's memory.
 -- 0x5f2d=1 turns on mouse + keyboard ("devkit mode")
 poke(0x5f2d,1)
 -- 0x5f5c=255: btnp() doesn't auto-repeat while a button
 -- is held, so one press never triggers two menus
 poke(0x5f5c,255)
 last_mx,last_my=stat(32),stat(33)
 load_stash()
 modes={
  title={update_title,draw_title},
  doghouse={update_doghouse,draw_doghouse},
  raid={update_raid,draw_raid},
  extracted={update_end,draw_end},
  dead={update_end,draw_end},
 }
 mode,menu_pick,gun_pick,msg,msg_timer="title",1,1,"",0
 mouse_aim=false
end

function _update()
 -- mouse moved or clicked = mouse aim. x button = pad aim.
 local mx,my=stat(32),stat(33)
 if mx~=last_mx or my~=last_my or stat(34)>0 then mouse_aim=true end
 if btn(5) then mouse_aim=false end
 last_mx,last_my=mx,my
 -- stat(30) = "a key was typed", stat(31) = which key
 key_pressed=nil
 while stat(30) do key_pressed=stat(31) end
 msg_timer=msg_timer-1
 modes[mode][1]()
end

function _draw()
 modes[mode][2]()
end
__gfx__
00000000000040000000400000006060000060600000000000080000000000000000000000000000000000000000000000000000000000000000000000000000
00000000900499909004999060006660600066600000000000080000006060000000000000000000000000000000000000000000000000000000000000000000
00000000900091999000919960066b6b60066b6b0000000000000000006060000000000000000000000000000000000000000000000000000000000000000000
00000000090099f2090099f206066e6606066e66000a7000880808800cc7cc660000000000000000000000000000000000000000000000000000000000000000
00000000099999000999990000cccc0000cccc00000aa000000000006cccc6860000000000000000000000000000000000000000000000000000000000000000
0000000009ff956609ff95660cc7c5560cc7c5560000000000080000000600660000000000000000000000000000000000000000000000000000000000000000
0000000009009050009090500c00c05000c0c0500000000000080000008228000000000000000000000000000000000000000000000000000000000000000000
00000000040004000040400006000600006060000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000999900000000000000000000000070000000000000000000000000000000000000000000000000000000000000000000000000
0a0a0a000000000003333330099aa99055555555004f4400aa0000aa000000000000000000000000000000000000000000000000000000000000000000000000
0a0a0a000990099003bbbb3099a99a9956656656044f4f40a7a00a9a000000000000000000000000000000000000000000000000000000000000000000000000
0333333009f99f9003b33b3099aaa9995d55d5554f4444f40aa77a90000000000000000000000000000000000000000000000000000000000000000000000000
03bbbb30009ff90003bbbb3099a99a9956656656888888880aaaa990000000000000000000000000000000000000000000000000000000000000000000000000
0333333009f99f9003333330099aa9905555555587788778a7a00a9a000000000000000000000000000000000000000000000000000000000000000000000000
033333300990099000000000009999000a0a0a0008888880aa000099000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000022220000000000000000000000000000000000000000000000000000000000000000000000000000000000
33333333555555554444444476666667363333632222222222222222b3b3b3b3331111335555555588888888bbbbbbbb55555555000000000000000000000000
3333b333555555654244444465555556366336632944449224444442333333333133b3135555555580000008b000000b58888885000000000000000000000000
33333333555555554444442466566656363663632494494224000042b3bbbb3b13b3bb315555555580888808b0bbbb0b889cc988000000000000000000000000
3b33333356555555444444445555555536633663244994422400004233b33b331b3bb3b1aaaa555580800008b0b00b0b88888888000000000000000000000000
33333333555555552222222266656665363663632449944224000042b3b33b3b13bb3b31aaaa555580888808b0bbbb0b88888888000000000000000000000000
333333b355555555444442445555555536633663249449422400004233bbbb33313bb3135555555580000808b0b0000b889cc988000000000000000000000000
33333333555565554444444466566656363333632944449224444442b3333333331411335555555580888808b0b0000b58888885000000000000000000000000
33b333335555555544244444555555553633336322222222222222223b3b3b3b333443335555555588888888bbbbbbbb55555555000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
__label__
10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000001000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000010000000000
00000000000000000000000000000000000000100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999900000000000000
00000000000000900000000000000000000000000000000000000000010000000000000000000000000000000000000000000000000000000900000000000000
00000000000000900000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001000000900000000000000
00000000000000900000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000900000000000000
00000000000000900000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000900000000000000
00000000000000900000000000000000000000000066600660066066606660666000006660666006606660000000000000000000000000000900000000000000
00000000000000900000000000000000000000000060006000600060606060600000006000606060606660000000000000000000000000000900000000000000
00000000000000900000000000000000000000000066006660600066606660660000006600660060606060000000000000000000000000000900000000000000
00000000000000900000000000000000000000000060000060600060606000600000006000606060606060000000000000000000000000000900000000000000
00000000000000900000000000000000000000000066606600066060606000666000006000606066006060000000000000000000000000000900000000000000
00000000000000900000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000910000000000000
00000000000000900000000000000000000100000000000000000000000000000000000000000000000000000000000000000000000000000900000000000000
00000000000000900000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000900000000000000
00000000000000900000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000900000000000000
00000000000000900000000000000000000000000099900000999000009990000090900000099000009090000000000000000000000000000900000000000000
00000000000000900000000000000000000000000090900000909000009090000090900000909000009090000000000000000001000000000900000000000000
00000000000000900000000000000000000000000099000000999000009900000099000000909000009090000000000000000000000000000900000000000000
00000000000000900000000000000000000000000090900000909000009090000090900000909000009990000000000000000000000000000900000000000000
00000000000000900000000000000000000000000099900000909000009090000090900000990000000900000000000000000000000000000900000000000000
00000000000000900000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000900000000000000
00000000000000900000000000000000000000000000000000000000000000000000000000000000000000000000100000000000000000000900000000000000
00000000000000900000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000900000000000000
00000000000000900000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000900000000000000
00000000000000900000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000010900000000000000
00000000000000999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999900000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000004444000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000004444000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000001000000000000000000000004444000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000004444000000000000000000000100000000000000000000000000000000000000
00000000000000000000000000000000000000000000000099990000000044449999999999990000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000099990000000044449999999999990000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000099990000000044449999999999990000000000000000000000000000000000000000000000000000
00000000000000000000000000000100000000000000000099990000000044449999999999990000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000099990000000000009999111199999999000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000099990000000000009999111199999999000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000099990000000000009999111199999999000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000099990000000000009999111199999999000000000000000001000000000000000000000000000000
000000000000000000100000000000000000000000000000000099990000000099999999ffff2222000000000000000000000000000000000000000000000000
000000000000000000000000000000000000000000000000000099990000000099999999ffff2222000000000000000000000000000000000000000000000000
000000000000000000000000000000000000000000000000000099990000000099999999ffff2222000000000000000000000000000000000000000000000000
000000000000000000000000000000000000010000000000000099990000000099999999ffff2222000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000009999999999999999999900000000000000100000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000009999999999999999999900000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000009999999999999999999900000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000009999999999999999999900000000000000000000000000000000000000000000000000000000
00000000000000000000000000100000000000000000000000009999ffffffff9999555566666666000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000009999ffffffff9999555566666666000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000009999ffffffff9999555566666666000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000009999ffffffff9999555566666666000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000009999000000009999000055550000000000000000001000000000000000000000000000000000
00000000000000010000000000000000000000000000000000009999000000009999000055550000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000009999000000009999000055550000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000009999000000009999000055550000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000004444000000000000444400000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000004444000000000000444400000000000100000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000004444000000000000444400000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000004444000000000000444400000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000010000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
000000000000100000000000ddd00000ddd0d0d0ddd0ddd00000ddd0ddd00dd00dd00000ddd00000dd00ddd0ddd0ddd0d0d0ddd0000000000000000000000000
000000000000000000000000d0d00000d0d0d0d0d000d0000000d0d00d00d000d0d00000d0d00000d0d0d000ddd0d0d0d0d0d000000000000000000000000000
000000000000000000000000ddd00000dd00d0d0dd00dd000000ddd00d00d000d0d0ddd0ddd00000d0d0dd00d0d0ddd0dd00dd00000000000000000000000000
000000000000000000000000d0d00000d0d0d0d0d000d0000000d0000d00d000d0d00000d0d00000d0d0d000d0d0d0d0d0d0d000000000000000000000000000
000000000000000000000000d0d00000d0d00dd0d000d0000000d000ddd00dd0dd000000ddd00000ddd0ddd0d0d0d0d0d0d0ddd0000000000000000000000000
01000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000010000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000aa0aaa0aaa00aa0a0a000000000aaa0aaa00000000000000000000000000000000000000000000000000000000000
0000000001000000000000000000000000a0000a00a0a0a000a0a00a000000a0a0a0a00000000000000000000000000000000000000000000000000000000000
0000000000000000000000000000000000aaa00a00aaa0aaa0aaa000000000a0a0aa000000000000000000000000000000000000000000000000000000000000
000000000000000000000000000000000000a00a00a0a000a0a0a00a000000a0a0a0a00000000000000000000000000000000000000000000000000000000000
0000000000000000000000000000000000aa000a00a0a0aa00a0a000000000aaa0a0a00000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000100000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000010
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000010000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000010000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000001000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000007770777077700770077000007770007070700000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000007070707070007000700000000070070070700000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000007770770077007770777000000700170007000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000007000707070000070007000007000070070700000000000000000000000000000000000000000010000
00000000000000000000000000000000000000000000007000707077707700770000007770700070700000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000010000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00010000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000001000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000010000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000010000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
__gff__
0000000000000000000000000000000000000000000000000000000000000000000000030107030803000000030000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
__map__
2828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828280000000000000000000000000000000000000000000000000000000000000000
2820202020202020202020202020202020202020202024202020202020202020202020202020202020202020272727272020202020202020202020202020202020202020202020202020202020202020202020202020202020202020202020280000000000000000000000000000000000000000000000000000000000000000
2820202023232323232323232323232323232323202024202020202020202020202020202020202020202020212121212020202023232323232323232323232323232323232320202020202020202020202020202020202020202020202020280000000000000000000000000000000000000000000000000000000000000000
2820202023222522222222222322222222222523202024202023232323232323232323232323232320202020212121212020202023222522222222222322252222222222222320202020202323232323232323232323232323232323202020280000000000000000000000000000000000000000000000000000000000000000
2820202023222222222222222322222222222223202024202023222522222222222222222a22222320202020212121212028202023222222222222222322222222222a2222232020202020232225222222222222222222222a222223202520280000000000000000000000000000000000000000000000000000000000000000
28202020232222222a2222222322222222222223202024202023222222222222222222222222222320202020212121212028202023222222222222222222222222222222222320202020202322222222222222222222222222222223202020280000000000000000000000000000000000000000000000000000000000000000
2820202022222222222222222322222222222223202020202023232323232322232323232222222220202020212c21212020202023222222222222222222222222222222222320202020202323232323232323232323232223232323202020280000000000000000000000000000000000000000000000000000000000000000
2820202023222222222222222323232223232323202020202023222222222222222222222222222320202020212121212020202023222222222222222322222222222222222320202020202222222222222222222222222222222223202020280000000000000000000000000000000000000000000000000000000000000000
2820252023222222222222222222222222222223202024202023222222222a222222222222222223202020202121212120202020232222222a2222222322222222222222222320202020202322222222222222222222222222222223202020280000000000000000000000000000000000000000000000000000000000000000
282020202322222222222222222222222a2222232020242020232222222222222222222222252223202020202121212120202020232222222222222223222222222222222223202020202023222222222a2222222222222222222223202020280000000000000000000000000000000000000000000000000000000000000000
282028202322222222222222222225222222222320282420202323232323232222232323232323232020202021212a212028202023222222222222222322222222222225222320202020202322222222222222222222222222222523202020280000000000000000000000000000000000000000000000000000000000000000
2820202023232323232323222223232323232323202024202020202020202020202020202020202024242424212121212424242423232322222323232323232322222323232320202020202323232323232322222323232323232323202020280000000000000000000000000000000000000000000000000000000000000000
282020202020202020202020202020202020202020202420202020202028282020202a202020202020202020212121212020252020202020202020202020202020202020202020202820202020202020202020202020202020202020202020280000000000000000000000000000000000000000000000000000000000000000
2820202020202020202020202020202020202020202520202020202020202020202020202020202020202020212121212020202020202020202020202020202020202020202020202020202020202020202020202020202020202020202020280000000000000000000000000000000000000000000000000000000000000000
28272721212121212121212121212121212121212121212c2121212121212121212121212121212121212121212121212121212121212121212121212121212121212121212121212121212121212121212121212c21212121212121212727280000000000000000000000000000000000000000000000000000000000000000
28272721292921212929212129292121292921212929212129292a212929212129292121292921212929212121212121292921212929212129292c212929212129292121292921212929212129292121292921212929212129292121292727280000000000000000000000000000000000000000000000000000000000000000
2827272121212121212c2121212121212121212121212121212121212121212121212121212121212121212121212121212121212121212121212121212121212a2121212121212c21212121212121212a2121212121212121212121212727280000000000000000000000000000000000000000000000000000000000000000
282727212121212121212121212121212121212121212121212121212121212121212121212c212121212121212121212121212121212121212121212121212121212121212121212121212121212121212121212121212121212121212727280000000000000000000000000000000000000000000000000000000000000000
28202020202020202020202020202a2020202020202020202020202020202020202020202020202020202020212121212020202020202020202020202020202020202020202025202020202020202020202020202020202020202020202020280000000000000000000000000000000000000000000000000000000000000000
2820202020202020202020202020202020202020202028202020202820202020202020202020202020252020212121212020202020202020202020202020202020202424242424242020242424242424242424242424202024242424242520280000000000000000000000000000000000000000000000000000000000000000
2820202023232323232322222323232323232028202020202020202020202020202020202020202024242424212121212424242423232323232222232323232323202020202020202020202020202020202020202020202020202020202020280000000000000000000000000000000000000000000000000000000000000000
2820202023222222222222222222222225232020202023232323232323222223232323232323232020202020212121212020202023222222222222222222222523202020202020202020202020202020202020202020202020202020202020280000000000000000000000000000000000000000000000000000000000000000
2820202023222222222222222222222222232020202023222222222222222222222222222222232020202020212121212020202023222222222222222222222223202020202023232323232322222323232323232222232323232320202020280000000000000000000000000000000000000000000000000000000000000000
2820202023222222222222222222222222232020202023222225252222222222222522222222232020282020212121212020202023222222222222222222222223202020202023222222222222222222232222222222222225222320202020280000000000000000000000000000000000000000000000000000000000000000
2820202023232323232323232322222222232020202023222222222222222a2222222222222222202020202021212c212028202023222222222223232323232323202020202023222222222222222222232222222222222222222320202020280000000000000000000000000000000000000000000000000000000000000000
2820202023222222222222222222222222222020202022222222222222222222222222222222222020202020212121212020202022222222222222222222222223202020202023222222222222222222232222222222222222222320202020280000000000000000000000000000000000000000000000000000000000000000
282020202322222222222a2222222222222320202020232222222522222225222222252222222320202020202121212120202020232222222a222222222222222320202020202322222222222a222222222222222222222222222320202020280000000000000000000000000000000000000000000000000000000000000000
28202020232222222222222222222222222320202020232222222222222222222222222225222320202020202121212120202020232222222222222222222222232020202020232222222222222222222322222222222a2222222320202020280000000000000000000000000000000000000000000000000000000000000000
2820202023252222222222222222222222232028202023232323232323232323232323232323232020202020212c21212020202023222522222222222222222223202020202023222522222222222222232222222222222222222320202020280000000000000000000000000000000000000000000000000000000000000000
28202020232323232323232323232323232320202b20202020202020202020202020202020202020202020202b2121212020202023232323232323232323232323202b20202023232323232323232323232323232323232323232320202020280000000000000000000000000000000000000000000000000000000000000000
2820202020202020202020202020202020202020202020202020202020202020282020202020202020202020212121212020202020202020202020202020202020202020202020202020202020202020202020202020202020202020202020280000000000000000000000000000000000000000000000000000000000000000
2828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828282828280000000000000000000000000000000000000000000000000000000000000000
__sfx__
00020000226701c66016640126300e610000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
000200001e360163500e6400a62000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00030000142710e2710a2510623500000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
000300001a0501f050220502604500000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
000400002c6400000000000266501e145000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00070000183501c3501f3502435024342243250000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
000200003263500000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
000800001e2611a26116251122510e2410a2350000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00050000146411a631106250000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
000300001a67016670126600e6500a630086200661000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
000300002443029425000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
000500001b7341f74022740207301b725000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00020000266601e650186301261000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
0003000019361132500f625000001b361152500f62500000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
0003000024630000001f6300000026620000002162500000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000

