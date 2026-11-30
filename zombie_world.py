"""Authoritative shared zombie arena. Values are provisional gameplay configuration."""
import math

COUNT = 3
HP = 100
HIT_DAMAGE = 5
RIFLE_RANGE = 60.0
DAMAGE = 5
SWORD_DAMAGE = 150
KILL_HEAL = 10
SWORD_AREA_RANGE = 5.0
DETECT = 16.0
LEASH = 35.0
SPEED = 2.8
ATTACK_RANGE = 1.75
ATTACK_INTERVAL = 1.5
RESPAWN = 8.0
RISE_TIME = 1.4
TICK = 0.15
CENTER = (1000.0, 1000.0)
PORTAL = (1000.0, 987.5)
ENTRY = (1000.0, 1000.0)
MAX_ATTACKERS = 3

def distance(a,b):
    return math.hypot(a[0]-b[0],a[1]-b[1])

def safe(p):
    return distance(p,PORTAL)<5.5 or distance(p,ENTRY)<4.5 or (abs(p[0]-1000)<2.5 and 987.5<=p[1]<=1000)

def initial(now):
    mobs=[]
    # Five concentric rings; offset successive rings, no crowd in the exit lane.
    for ring,count in enumerate((COUNT,)):
        radius=10.0+ring*4.8
        for i in range(count):
            a=2*math.pi*(i+0.5*(ring%2))/count
            x=1000+radius*math.cos(a)
            z=1000+radius*math.sin(a)
            if safe((x,z)): x += 5.0 if x>=1000 else -5.0
            m={'id':len(mobs),'x':round(x,3),'z':round(z,3),'sx':round(x,3),'sz':round(z,3),'hp':HP,'angle':round(a,4),'state':'idle','until':0.0,'attack_at':now+1.0+(i%5)*0.12,'life':0}
            mobs.append(m)
    return {'at':now,'mobs':mobs,'hp_version':2,'wave':1,'phase':'waves','next_wave':0,'test_count':COUNT,'test_waves':1,'helpers_disabled':False,'round_id':int(now*1000)}

def migrate(arena):
    if 'round_id' not in arena or arena.get('test_count')!=COUNT or arena.get('test_waves')!=1 or arena.get('helpers_disabled') is not False:
        arena.clear()
        arena.update(initial(0))
    # Existing persisted arenas must also use the new HP, not just fresh spawns.
    if arena.get('hp_version')!=2:
        for m in arena['mobs']:
            m['hp']=min(HP,max(0,int(m['hp'])))
        arena['hp_version']=2
    arena.setdefault('wave',1)
    arena.setdefault('phase','waves')
    arena.setdefault('next_wave',0)
    return arena

def pos2(p):
    p=p.get('pos',[0,0,0])
    return (p[0],p[2])

def step(arena,players,now):
    dt=min(0.4,max(0.0,now-arena['at']))
    if dt<TICK: return False
    arena['at']=now
    living=[(key,p) for key,p in players.items() if p.get('map_id')=='bosses' and p.get('hp',0)>0 and now-p.get('seen',0)<3 and not safe(pos2(p))]
    advance_wave(arena,now)
    attackers={}
    mobs=arena['mobs']
    for m in mobs:
        if m['hp']<=0:
            continue
        if m.get('kind')=='boss':
            boss_step(arena,m,living,now,dt)
            continue
        if m['state'] in ('rise','hit') and now<m['until']: continue
        p0=(m['x'],m['z'])
        nearby=[(distance(p0,pos2(p)),key,p) for key,p in living if p.get('hp',0)>0]
        target=min(nearby,key=lambda v:v[0]) if nearby else None
        if target and (m.get('kind')=='helper' or (target[0]<=DETECT and distance((m['sx'],m['sz']),pos2(target[2]))<=LEASH)):
            dist,key,p=target
            tx,tz=pos2(p)
            dx,dz=tx-m['x'],tz-m['z']
            m['angle']=math.atan2(dx,dz)
            if dist<=ATTACK_RANGE:
                if attackers.get(key,0)<MAX_ATTACKERS:
                    attackers[key]=attackers.get(key,0)+1
                    if now>=m['attack_at']:
                        p['hp']=max(0,p['hp']-(3 if m.get('kind')=='helper' else DAMAGE))
                        if p['hp']==0: p['respawn_at']=now+3
                        m.update(state='attack',until=now+0.65,attack_at=now+ATTACK_INTERVAL)
                    elif m['state']!='attack' or now>=m['until']: m['state']='idle'
                else: m['state']='idle'
                continue
            if m['state']=='attack' and now<m['until']: continue
            goal=(tx,tz)
        else:
            # Slowly patrol around the original spawn location.
            phase=now*0.13+m['id']*1.731
            goal=(m['sx']+math.cos(phase)*2.2,m['sz']+math.sin(phase)*2.2)
        dx,dz=goal[0]-m['x'],goal[1]-m['z']
        dist=math.hypot(dx,dz)
        if dist<0.15:
            m['state']='idle'
            continue
        pace=6.0 if target and m.get('kind')=='helper' else (SPEED if target and target[0]<=DETECT else 0.75)
        stride=min(dist,pace*dt)
        nx,nz=m['x']+dx/dist*stride,m['z']+dz/dist*stride
        # Slight local separation keeps many mobs from occupying the same spot.
        for other in mobs:
            if other is m or other['hp']<=0: continue
            sx,sz=nx-other['x'],nz-other['z']
            separation=math.hypot(sx,sz)
            if 0.001<separation<0.72:
                push=min(0.13,(0.72-separation)*0.24)
                nx+=sx/separation*push
                nz+=sz/separation*push
        if safe((nx,nz)):
            m['state']='idle'
            continue
        m['x'],m['z']=round(nx,3),round(nz,3)
        m['angle']=round(math.atan2(dx,dz),4)
        m['state']='run' if pace>=SPEED else 'walk'
    return True

def rifle_damage(dist):
    """Damage falls by one per 10m band; endpoints included in the nearer band."""
    if dist > RIFLE_RANGE:
        return 0
    return 9-max(1, math.ceil(max(0.0,dist)/10.0))

def damage_mob(m,damage,now):
    m['hp']=max(0,m['hp']-damage)
    if m['hp']==0: m.update(state='dead',until=now+RESPAWN)
    else: m.update(state='hit',until=now+0.18)

def damage_and_reward(m,damage,now,me):
    if m['hp']<=0: return
    damage_mob(m,damage,now)
    if m['hp']==0 and me.get('hp',0)>0:
        me['hp']=min(me.get('max_hp',100),me['hp']+KILL_HEAL)

def sword_area_targets(arena,me):
    px,pz=pos2(me)
    for m in arena['mobs']:
        if m['hp']<=0 or m['state']=='rise': continue
        dx,dz=m['x']-px,m['z']-pz
        dist=math.hypot(dx,dz)
        if dist>SWORD_AREA_RANGE+(1 if m.get('kind')=='boss' else 0): continue
        yield m

def apply_hits(arena,me,hits,now,generation):
    if me.get('map_id')!='bosses' or me.get('hp',0)<=0 or generation!=me.get('generation'): return
    if not isinstance(hits,list): return
    seen=me.setdefault('zombie_seen',[])
    for hit in hits[:8]:
        if not isinstance(hit,dict): continue
        seq=str(hit.get('seq',''))[:80]
        if not seq or seq in seen: continue
        seen.append(seq)
        del seen[:-96]
        if hit.get('mode')=='sword_area':
            # The server derives the complete area from its validated pose and
            # equipped weapon. No client damage or target list is trusted.
            if me.get('weapon',0) or not me.get('gear',{}).get('sword',0): continue
            if now-me.get('zombie_last_hit',-100)<0.16: continue
            me['zombie_last_hit']=now
            for mob in sword_area_targets(arena,me):
                damage_and_reward(mob,SWORD_DAMAGE,now,me)
            continue
        i=hit.get('id')
        # Godot JSON may encode integral IDs as floating-point numbers.
        if type(i) not in (int,float) or not math.isfinite(i) or not 0<=i<=103 or int(i)!=i: continue
        m=next((mob for mob in arena['mobs'] if mob['id']==int(i)),None)
        if m is None: continue
        if m['hp']<=0 or m['state']=='rise' or hit.get('life')!=m['life']: continue
        armed=bool(me.get('weapon',0))
        dist=distance(pos2(me),(m['x'],m['z']))
        max_range=RIFLE_RANGE if armed else (SWORD_AREA_RANGE if me.get('gear',{}).get('sword',0) else 3.2)
        if dist>max_range+(2 if m.get('kind')=='boss' else 0): continue
        # Server determines damage and rate; the client does not send damage.
        if now-me.get('zombie_last_hit',-100)<0.16: continue
        me['zombie_last_hit']=now
        damage=rifle_damage(dist) if armed else (SWORD_DAMAGE if me.get('gear',{}).get('sword',0) else HIT_DAMAGE)
        damage_and_reward(m,damage,now,me)

def special_mob(i,x,z,hp,kind,now):
    return dict(id=i,x=x,z=z,sx=x,sz=z,hp=hp,angle=0,state='rise',until=now+RISE_TIME,attack_at=now+3,life=0,kind=kind)

def ensure_helpers(arena,now):
    boss=next((m for m in arena['mobs'] if m['id']==100),None)
    if boss is None or boss['hp']>7000: return
    ids={m['id'] for m in arena['mobs']}
    for i,offset in enumerate((-5,5),101):
        if i not in ids:
            arena['mobs'].append(special_mob(i,boss['x']+offset,boss['z'],500,'helper',now))

def advance_wave(arena,now):
    if arena['phase']=='boss': ensure_helpers(arena,now)
    if arena['phase']=='waves' and not any(m['hp']>0 for m in arena['mobs']):
        if not arena['next_wave']: arena['next_wave']=now+5
        if now<arena['next_wave']: return
        arena['next_wave']=0
        if arena['wave']<1:
            arena['wave']+=1
            for m in arena['mobs']:
                m.update(x=m['sx'],z=m['sz'],hp=HP,state='rise',until=now+RISE_TIME,attack_at=now+3,life=m['life']+1)
        else:
            arena['phase']='boss'
            arena['mobs'].append(special_mob(100,1012,1000,10000,'boss',now))
    elif arena['phase']=='boss' and not any(m['hp']>0 for m in arena['mobs']):
        if not arena['next_wave']: arena['next_wave']=now+5
        if now>=arena['next_wave']:
            arena['next_wave']=0
            arena['phase']='boss2'
            arena['mobs'].append(special_mob(103,1012,1000,10000,'boss',now))
    elif arena['phase']=='boss2' and not any(m['hp']>0 for m in arena['mobs']):
        arena['phase']='complete'

def boss_step(arena,m,living,now,dt):
    if m['state']=='rise' and now<m['until']: return
    targets=[p for _,p in living if p['hp']>0]
    if not targets:
        m['state']='idle'
        m['cast_at']=0
        return
    target=min(targets,key=lambda p:distance((m['x'],m['z']),pos2(p)))
    tx,tz=pos2(target)
    dx,dz=tx-m['x'],tz-m['z']
    dist=math.hypot(dx,dz)
    m['angle']=math.atan2(dx,dz)
    if m.get('cast_at'):
        if now<m['cast_at']: return
        m['cast_at']=0
        for p in targets:
            if distance((m['x'],m['z']),pos2(p))<=2.5:
                p['hp']=max(0,p['hp']-3)
                if not p['hp']: p['respawn_at']=now+3
        m.update(state='attack',until=now+1,attack_at=now+4)
        return
    if m['id']==100: ensure_helpers(arena,now)
    if dist<=2.5 and now>=m['attack_at']:
        m.update(state='cast',until=now+1.5,cast_at=now+1.5)
    elif dist>2.0:
        stride=min(dist-2.0,dt*8.0)
        m['x']+=dx/dist*stride
        m['z']+=dz/dist*stride
        m['state']='run'
    elif now>=m['until']: m['state']='idle'

def snapshot(arena,now):
    return [[m['id'],round(m['x'],3),round(m['z'],3),round(m['angle'],4),m['hp'],m['state'],m['life'],
             round(max(0.0,m['until']-now),2) if m['state'] in ('dead','rise','hit','attack','cast') else 0.0,arena['wave'],arena['phase'],arena.get('round_id',0)] for m in arena['mobs']]
