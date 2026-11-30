import unittest
import zombie_world as z

class ArenaTest(unittest.TestCase):
    def test_population(self):
        a=z.initial(10)
        self.assertEqual(len(a['mobs']),z.COUNT)
        self.assertEqual(len({m['id'] for m in a['mobs']}),z.COUNT)
        self.assertTrue(all(not z.safe((m['x'],m['z'])) for m in a['mobs']))
    def test_pursuit_attack_and_respawn(self):
        a=z.initial(10); m=a['mobs'][0]
        p={'map_id':'bosses','pos':[m['x']+1,0,m['z']],'hp':100,'seen':12,'generation':0,'weapon':0}
        z.step(a,{'p':p},12)
        self.assertEqual(p['hp'],95)
        p['hp']=100
        for i in range(20):
            z.apply_hits(a,p,[{'seq':str(i),'id':float(m['id']),'life':0}],13+i,0)
            self.assertEqual(m['hp'],100-(i+1)*5)
        self.assertEqual(m['state'],'dead')
        self.assertEqual(m['hp'],0)
        self.assertEqual(m['until'],32+8)
        self.assertEqual(m['hp'],0)
        for other in a['mobs']: other['hp']=0
        z.step(a,{},m['until']+0.1)
        z.step(a,{},m['until']+5.2)
        self.assertEqual(a['phase'],'boss')
        self.assertEqual(a['mobs'][-1]['hp'],10000)
        self.assertEqual(m['hp'],0)
    def test_dedup(self):
        a=z.initial(10); m=a['mobs'][0]
        p={'map_id':'bosses','pos':[m['x'],0,m['z']],'hp':100,'generation':0,'weapon':1}
        hit={'seq':'a','id':0,'life':0}
        z.apply_hits(a,p,[hit],11,0)
        z.apply_hits(a,p,[hit],12,0)
        self.assertEqual(m['hp'],92)
    def test_rifle_twenty_hits_and_migration(self):
        a=z.initial(10); m=a['mobs'][0]
        a.pop('hp_version'); m['hp']=120
        z.migrate(a)
        self.assertEqual(m['hp'],100)
        p={'map_id':'bosses','pos':[m['x']+40,0,m['z']],'hp':100,'generation':0,'weapon':1}
        for i in range(20):
            z.apply_hits(a,p,[{'seq':str(i),'id':0.0,'life':0}],11+i*0.25,0)
            self.assertEqual(m['hp'],100-(i+1)*5)
        self.assertEqual(m['state'],'dead')
        for other in a['mobs']: other['hp']=0
        z.step(a,{},m['until']+0.2)
        z.step(a,{},m['until']+5.3)
        self.assertEqual(m['hp'],0)
        self.assertEqual(a['phase'],'boss')
    def test_rifle_distance_bands_and_limit(self):
        for dist,damage in [(0,8),(10,8),(20,7),(30,6),(40,5),(50,4),(60,3),(60.01,0)]:
            self.assertEqual(z.rifle_damage(dist),damage)
            a=z.initial(10); m=a['mobs'][0]
            p={'map_id':'bosses','pos':[m['x']+dist,0,m['z']],'hp':100,'generation':0,'weapon':1}
            z.apply_hits(a,p,[{'seq':'test','id':0,'life':0}],11,0)
            self.assertEqual(m['hp'],100-damage)
        a=z.initial(10); m=a['mobs'][0]
        p={'map_id':'bosses','pos':[m['x']+50,0,m['z']],'hp':100,'generation':0,'weapon':0}
        z.apply_hits(a,p,[{'seq':'punch','id':0,'life':0}],11,0)
        self.assertEqual(m['hp'],100)
    def test_sword_fifty_damage_two_strikes_and_no_range_buff(self):
        a=z.initial(10); m=a['mobs'][0]
        p={'map_id':'bosses','pos':[m['x']+1,0,m['z']],'hp':100,'generation':0,'weapon':0,'gear':{'sword':1}}
        for i in range(1):
            z.apply_hits(a,p,[{'seq':'slash'+str(i),'id':0,'life':0}],11+i,0)
            self.assertEqual(m['hp'],max(0,100-(i+1)*z.SWORD_DAMAGE))
        self.assertEqual(m['state'],'dead')
        a=z.initial(10); m=a['mobs'][0]
        p['pos']=[m['x']+10,0,m['z']]
        z.apply_hits(a,p,[{'seq':'too-far','id':0,'life':0}],20,0)
        self.assertEqual(m['hp'],100)
    def test_sword_area_hits_all_directions_once_not_outside(self):
        a=z.initial(10)
        px,pz=1050,1050
        for i,(dx,dz) in enumerate([(0,-5),(0,5.01),(5,0)]):
            a['mobs'][i].update(x=px+dx,z=pz+dz)
        p={'map_id':'bosses','pos':[px,0,pz],'angle':0.0,'hp':40,'generation':0,'weapon':0,'gear':{'sword':1}}
        hit={'seq':'area1','mode':'sword_area'}
        z.apply_hits(a,p,[hit,hit],11,0)
        self.assertEqual([m['hp'] for m in a['mobs'][:6]],[0,100,0])
        z.apply_hits(a,p,[{'seq':'area2','mode':'sword_area'}],12,0)
        self.assertEqual([m['hp'] for m in a['mobs'][:6]],[0,100,0])
        self.assertTrue(all(a['mobs'][i]['state']=='dead' for i in (0,2)))
        self.assertEqual(p['hp'],60)
        p['gear']['sword']=0
        p['angle']=3.141592653589793
        z.apply_hits(a,p,[{'seq':'no-sword','mode':'sword_area'}],13,0)
        self.assertEqual(a['mobs'][1]['hp'],100)
    def test_victory_only_after_last_boss(self):
        a=z.initial(10)
        for m in a['mobs']: m['hp']=0
        z.advance_wave(a,11)
        z.advance_wave(a,17)
        self.assertEqual(a['phase'],'boss')
        for m in a['mobs']: m['hp']=0
        z.advance_wave(a,18)
        self.assertEqual(a['phase'],'boss') # helpers must also be defeated
        for m in a['mobs']: m['hp']=0
        z.advance_wave(a,19)
        z.advance_wave(a,25)
        self.assertEqual(a['phase'],'boss2')
        final=next(m for m in a['mobs'] if m['id']==103)
        z.advance_wave(a,26)
        self.assertEqual(a['phase'],'boss2')
        final['hp']=0
        z.advance_wave(a,27)
        self.assertEqual(a['phase'],'complete')
        row=next(r for r in z.snapshot(a,27) if r[0]==103)
        self.assertEqual((row[4],row[9],row[10]),(0,'complete',a['round_id']))
if __name__=='__main__': unittest.main()
