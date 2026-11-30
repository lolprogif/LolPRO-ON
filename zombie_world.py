"""Authoritative shared zombie arena. Values are provisional gameplay configuration."""
import math

COUNT = 100
HP = 100
HIT_DAMAGE = 5
RIFLE_RANGE = 60.0
DAMAGE = 5
SWORD_DAMAGE = 50
KILL_HEAL = 10
SWORD_AREA_RANGE = 2.4
SWORD_AREA_DOT = 0.5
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
    for ring,count in enumerate((12,16,20,24,28)):
        radius=10.0+ring*4.8
        for i in range(count):
            a=2*math.pi*(i+0.5*(ring%2))/count
            x=1000+radius*math.cos(a)
            z=1000+radius*math.sin(a)
            if safe((x,z)): x += 5.0 if x>=1000 else -5.0
            m={'id':len(mobs),'x':round(x,3),'z':round(z,3),'sx':round(x,3),'sz':round(z,3),'hp':HP,'angle':round(a,4),'state':'idle','until':0.0,'attack_at':now+1.0+(i%5)*0.12,'life':0}
            mobs.append(m)
    return {'at':now,'mobs':mobs,'hp_version':2}

def migrate(arena):
    # Existing persisted arenas must also use the new HP, not just fresh spawns.
    if arena.get('hp_version')!=2:
        for m in arena['mobs']:
            m['hp']=min(HP,max(0,int(m['hp'])))
        arena['hp_version']=2
    return arena

def pos2(p):
    p=p.get('pos',[0,0,0])
    return (p[0],p[2])

def step(arena,players,now):
    dt=min(0.4,max(0.0,now-arena['at']))
    if dt<TICK: return False
    arena['at']=now
    living=[(key,p) for key,p in players.items() if p.get('map_id')=='bosses' and p.get('hp',0)>0 and now-p.get('seen',0)<3 and not safe(pos2(p))]
    attackers={}
    mobs=arena['mobs']
    for m in mobs:
        if m['hp']<=0:
            if now>=m['until']:
                m.update(x=m['sx'],z=m['sz'],hp=HP,state='rise',until=now+RISE_TIME,attack_at=now+RISE_TIME+ATTACK_INTERVAL,life=m['life']+1)
            continue
        if m['state'] in ('rise','hit') and now<m['until']: continue
        p0=(m['x'],m['z'])
        nearby=[(distance(p0,pos2(p)),key,p) for key,p in living if p.get('hp',0)>0]
        target=min(nearby,key=lambda v:v[0]) if nearby else None
        if target and target[0]<=DETECT and distance((m['sx'],m['sz']),pos2(target[2]))<=LEASH:
            dist,key,p=target
            tx,tz=pos2(p)
            dx,dz=tx-m['x'],tz-m['z']
            m['angle']=math.atan2(dx,dz)
            if dist<=ATTACK_RANGE:
                if attackers.get(key,0)<MAX_ATTACKERS:
                    attackers[key]=attackers.get(key,0)+1
                    if now>=m['attack_at']:
                        p['hp']=max(0,p['hp']-DAMAGE)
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
        pace=SPEED if target and target[0]<=DETECT else 0.75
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
        m['state']='run' if pace==SPEED else 'walk'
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
    angle=me.get('angle',0.0)
    fx,fz=math.sin(angle),math.cos(angle)
    for m in arena['mobs']:
        if m['hp']<=0 or m['state']=='rise': continue
        dx,dz=m['x']-px,m['z']-pz
        dist=math.hypot(dx,dz)
        if dist>SWORD_AREA_RANGE: continue
        if dist>0.000001 and (dx*fx+dz*fz)/dist<SWORD_AREA_DOT: continue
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
        if type(i) not in (int,float) or not math.isfinite(i) or not 0<=i<len(arena['mobs']) or int(i)!=i: continue
        m=arena['mobs'][int(i)]
        if m['hp']<=0 or m['state']=='rise' or hit.get('life')!=m['life']: continue
        armed=bool(me.get('weapon',0))
        dist=distance(pos2(me),(m['x'],m['z']))
        max_range=RIFLE_RANGE if armed else 3.2
        if dist>max_range: continue
        # Server determines damage and rate; the client does not send damage.
        if now-me.get('zombie_last_hit',-100)<0.16: continue
        me['zombie_last_hit']=now
        damage=rifle_damage(dist) if armed else (SWORD_DAMAGE if me.get('gear',{}).get('sword',0) else HIT_DAMAGE)
        damage_and_reward(m,damage,now,me)

def snapshot(arena,now):
    return [[m['id'],round(m['x'],3),round(m['z'],3),round(m['angle'],4),m['hp'],m['state'],m['life'],
             round(max(0.0,m['until']-now),2) if m['state'] in ('dead','rise','hit','attack') else 0.0] for m in arena['mobs']]
