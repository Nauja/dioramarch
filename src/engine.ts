// @ts-nocheck
import { SCENE_SOURCES, CHAIN_SOURCES } from './shaderSources';
import { Cancelled, DETAILS, exportScene } from './exportScene';
import { printScene } from './printScene';
import { openSound } from './sound';
import { openNarrator } from './narrator';

export function startEngine(){

const $ = id => document.getElementById(id), TAU = Math.PI*2;
const YEAR_S = 120, DAY_S = 48;            // seconds of show time per year and per day at 1x
const START = Date.UTC(2025, 2, 1);        // the year starts on 1 March
// Chapters: name, year, season, hour.
const SCENES = {
  village: {name:'Village', spans:[['New Year',.838,.856,[18.3,5.2]],['Founding',0,.65,null,0,0],['Balloon festival',.32,.48,null,1],
    ['Winter night',.83,.985,[17.5,6.8]],['Winter market',.83,.955],['First snow',.77,.83],['Thaw',.985,1],['Thaw',0,.04],['Leaf fall',.55,.74],['High summer',.27,.48],['Blossom',.09,.25]]},
  harbour: {name:'Harbour', wet:[[.06,.12],[.555,.64],[.665,.73]], spans:[['Raising the light',0,.30,null,0,0],
    ['The ghost ship',.455,.56,[21.8,4.2]],['New Year',.838,.856,[18.3,5.2]],['Aurora',.79,.96,[17.5,6.5]],['Autumn gale',.56,.635],['Autumn gale',.67,.725],
    ['Pack ice',.80,1],['Lights on',.29,.56,[20.2,3.8]],['Summer fleet',.29,.53],['Gorse in bloom',.05,.29]]},
  // wet: when it rains. near: how close the camera may come. calm: no fireworks, rainbow or shooting stars.
  // spans: what the timeline names, as the shader shows it: name, season from and to, then if it needs them hours,
  // first year and last year (from 0). The first match wins. Stories have one chapter per age instead.
  lake: {name:'Lake', wet:[[.045,.10],[.655,.72]], near:3.2, spans:[['New Year',.838,.856,[18.3,5.2]],['The lake fills',0,.25,null,0,0],['Ice fishing',.865,.935,[6,19]],['Dawn mist',.43,.70,[4,8]],
    ['Fireflies',.34,.45,[20.2,3.8],1],['Camp fire',.285,.51,[19.7,4.5],1],['Golden birches',.54,.71],['Bear family',.43,.54,[8,19.7],1],['Gone fishing',.28,.54,[6.5,18.5],1],['Ducklings',.09,.28,null,1]]},
  beach: {name:'Beach', wet:[[.19,.225],[.56,.70]], near:3.2, spans:[['Empty shore',0,.45,null,0,0],['Hatchlings',.43,.53,[4.6,10]],['Glowing waves',.34,.51,[19.3,4.7]],['Turtle night',.235,.41,[21.2,4.8]],
    ['Autumn storm',.575,.685],['New Year',.838,.856,[18.3,5.2]],['Lantern festival',.83,.95,[19,0]],['Surf season',.12,.54,[8.5,18.3]]]},
  volcano: {name:'Volcano', wet:[[3.40,3.62],[4.20,4.37]], yearSeconds:45, chapters:[['The vent',0,.60,11],['Birth',1,.45,18.2],['Rivers of fire',2,.55,20.5],['First green',3,.80,10],['Jungle',4,.42,9],['Temple',5,.50,17],['Eruption',6,.55,20.2],['Crater lake',7,.80,10]],
    ages:[
      {name:'The vent', date:'500,000 BC', beats:[[0,'Far below the waves, the sea bed cracks open.',7.6],[.45,'Layer by layer, a mountain grows where nobody can see it.',6.4]]},
      {name:'The birth', date:'300,000 BC', beats:[[0,'The sea begins to boil.',6.6],[.12,'An island breaks the surface in fire and ash.',8],[.75,'The waves try to take it back. They are too late.',7]]},
      {name:'Rivers of fire', date:'200,000 BC', beats:[[0,'The mountain is not finished.',7.4],[.15,'Lava runs down to the sea, and every flow adds new land.',6.2],[.8,'Then the fire sinks back into the rock.',7.4]]},
      {name:'First green', date:'50,000 BC', beats:[[0,'Black rock, salt wind, and nothing alive.',7],[.12,'Birds bring the first seeds.',6],[.55,'Moss finds the cracks, and rain finds the moss.',6]]},
      {name:'The jungle', date:'5,000 BC', beats:[[0,'The forest climbs almost to the crater.',6.6],[.45,'One morning, there are sails.',6.6],[.65,'Five huts, one fire, and a mountain that sleeps.',4.8]]},
      {name:'The temple', date:'about 900', beats:[[0,'They build steps to the mountain, to keep it asleep.',5],[.35,'Stone heads watch the sea.',5],[.6,'The ground is warm in the mornings. Nobody talks about it.',6]]},
      {name:'The eruption', date:'about 1450', beats:[[0,'The birds leave first.',6],[.22,'The mountain wakes.',7.6],[.40,'Everyone reaches the boats. The forest cannot.',8],[.75,'Ash falls on an empty island.',6.8]]},
      {name:'The crater lake', date:'today', beats:[[0,'Rain fills the broken summit.',6.4],[.20,'The green comes back, as it always does.',6.6],[.45,'A small tent stands beside the old stones. Down below, it is still warm.',5.4]]}
    ]},
  temple: {name:'Temple', wet:[[.255,.355]], near:3.2, spans:[['Foundations',0,.50,null,0,0],['New Year',.838,.856,[18.3,5.2]],['Cherry blossom',.055,.135],['Summer rain',.265,.345],['Fireflies',.325,.42,[19.8,4.2]],
    ['Floating lanterns',.44,.473,[18.8,5.2]],['Red maples',.60,.77],['Snow',.81,1]]},
  oasis: {name:'Oasis', wet:[[.585,.622]], near:3.2, spans:[['Sandstorm',.17,.24],['First palms',0,.17,null,0,0],['New Year',.838,.856,[18.3,5.2]],['Rare rain',.588,.619],['Desert bloom',.635,.75],['The buried king',.24,.588],
    ['A thousand stars',.75,1,[18.8,5.2]],['A thousand stars',0,.17,[18.8,5.2]],['Caravan',.75,1],['Caravan',0,.17]]},
  railway: {name:'Railway', wet:[[.515,.58]], near:3.2, spans:[['Laying the line',0,.48,null,0,0],['New Year',.838,.856,[18.3,5.2]],['Rain on the viaduct',.522,.573],['Snow train',.80,1],['Night train',.04,.80,[20,4]],
    ['Golden larches',.59,.75],['Balloon day',.30,.522,[6,18.5],1],['Spring express',.05,.30,[5.5,18.5]]]},
  cemetery: {name:'Cemetery', calm:true, wet:[[.365,.44]], yearSeconds:144, near:3.0, spans:[['Digging the first graves',0,.37,null,0,0],['Halloween night',.60,.79,[18.6,5.5]],['Lightning over the chapel',.37,.44,[20,4.5]],['Crows in the mist',.44,.54],['Pumpkins ripen',.54,.66],
    ['Snow on the stones',.79,1],['Night watch',0,1,[19.5,5]],['Wild flowers',.06,.34],['Among the graves',0,1]]},
  christmas: {name:'Christmas', yearSeconds:144, open:{age:1.795, day:.832}, near:2.8, spans:[['Building the village',0,.45,null,0,0],['Christmas Eve',.80,.83,[18,5]],['New Year',.83,.862,[18.3,5.2]],['Christmas market',.75,.89],['Ski season',.86,1],['First snow',.70,.752],
    ['The thaw',0,.11],['Golden larches',.55,.71],['Cows on the pasture',.11,.56]]},
  dinosaurs: {name:'Dinosaurs', calm:true, yearSeconds:45, near:2.8, chapters:[['The nest',0,.45,10],['The giants',1,.55,12],['The hunter',2,.48,11],['The mountain wakes',3,.55,19.5],['The last summer',4,.60,14],['The impact',5,.262,4.5],['The long winter',6,.35,12],['The dig',7,.75,12]],
    ages:[
      {name:'The nest', date:'66 million years ago', beats:[[0,'Six eggs in a ring of ferns. The ground is warm.',3.6],[.30,'One of them moves.',3],[.60,'Three small ones run in circles, for no reason at all.',4]]},
      {name:'The giants', date:'ten years later', beats:[[0,'You hear them before you see them.',6.4],[.40,'They walk round the lake, and the lake shakes.',5],[.75,'They have done this for a hundred million years.',7.2]]},
      {name:'The hunter', date:'that autumn', beats:[[0,'Something else walks here too.',5],[.30,'It has very small arms. Nobody mentions them.',3.8],[.68,'Today the horns were faster.',5.4]]},
      {name:'The mountain wakes', date:'a century later', beats:[[0,'The birds leave first.',7],[.26,'Then the mountain opens.',6],[.76,'By morning it has made itself some new land.',6.8]]},
      {name:'The last summer', date:'the last year', beats:[[0,'A good year. Plenty of rain, plenty of leaves.',6],[.35,'There is a new star in the evening.',7.8],[.70,'Every night it is a little brighter.',7.8]]},
      {name:'The impact', date:'one night', beats:[[0,'No one here has a word for it.',8],[.24,'It takes four seconds.',8.4],[.50,'Then the sky closes.',8]]},
      {name:'The long winter', date:'the years after', beats:[[0,'It snows ash. The sun is a rumour.',7],[.20,'Under the bones, something small and warm is awake.',3.8],[.60,'A fern comes up, and then another.',5]]},
      {name:'The dig', date:'today', beats:[[0,'Sixty-six million years later, somebody trips over a tooth.',6],[.25,'They work with brushes. There is no hurry any more.',4.2],[.60,'They put it back on its feet.',4.6],[.82,'Its arms are still very small.',3.6]]}
    ]},
  pirates: {name:'Pirates', wet:[[4.02,4.48]], yearSeconds:45, near:2.8, chapters:[['The landing',0,.32,12],['The gold',1,.76,21],['The hideout',2,.80,20.5],['The navy',3,.52,12.5],['The storm',4,.20,3.5],['The jungle',5,.62,11.5],['The divers',6,.62,10],['The beach',7,.82,13]],
    ages:[
      {name:'The landing', date:'1697', beats:[[0,'A good cove. It is not on any map.',7.4],[.34,'The rock was already like that.',4.6],[.62,'They light one fire, and post two lookouts.',5]]},
      {name:'The gold', date:'1698', beats:[[0,'They have had a very good year.',6.4],[.40,'Everyone agrees to share it equally.',5],[.66,'Everyone agrees to bury it first.',3.6]]},
      {name:'The hideout', date:'1701', beats:[[0,'Somebody builds a bridge. Somebody else tests it.',5.6],[.42,'The tavern stands on legs. By midnight it is the only one.',4.6],[.76,'There is one song. It has forty verses.',5.4]]},
      {name:'The navy', date:'1704', beats:[[0,'A light out at sea. Then no light.',6.8],[.32,'The navy has a warrant, and thirty-two guns.',6],[.76,'The navy goes home with the warrant.',6.8]]},
      {name:'The storm', date:'1705', beats:[[0,'The navy could not do it. The wind needs one night.',7],[.22,'She finds the rocks in the dark.',5],[.52,'Those who know about the gold leave in a small boat.',6.4]]},
      {name:'The jungle', date:'1890', beats:[[0,'Nobody comes.',7],[.34,'The leaves take back the tavern.',5],[.66,'The skull has seen worse.',4.4]]},
      {name:'The divers', date:'1978', beats:[[0,'They have sonar, and a very old letter.',7],[.42,'There she is.',4.2],[.68,'Cannons, bottles, one boot. No gold.',4.6]]},
      {name:'The beach', date:'today', beats:[[0,'It is on every map now.',7],[.50,'A child has a plastic spade.',4.4],[.78,'X was the spot.',3.2]]}
    ]},
  west: {name:'Wild West', wet:[[6.32,6.62]], yearSeconds:45, near:2.6, chapters:[['The creek',0,.48,12],['The rush',1,.46,14],['The town',2,.80,20.5],['The railway',3,.62,14],['The duel',4,.565,12],['The robbery',5,.66,13],['The ghost town',6,.76,15],['The film',7,.20,21.5]],
    ages:[
      {name:'The creek', date:'1848', beats:[[0,'A creek, some lizards, a great deal of nothing.',7],[.30,'A man washes his pan.',3.8],[.66,'He tells nobody. He tells one friend.',3.8]]},
      {name:'The rush', date:'1849', beats:[[0,'The friend told everyone.',6],[.34,'They all dig. The man who sells the shovels gets rich.',4.6],[.72,'At night they count it. Then they count it again.',4.6]]},
      {name:'The town', date:'1868', beats:[[0,'First the saloon. Then the rest of the town.',5.4],[.42,'The bank has a very thick door and a very thin back wall.',4],[.74,'The piano has eleven working keys.',3.6]]},
      {name:'The railway', date:'1876', beats:[[0,'They lay the last mile by lamplight.',6],[.30,'It is only two days late.',5],[.74,'Now the world can come here. It mostly sends letters.',5.4]]},
      {name:'The duel', date:'1881', beats:[[0,'Somebody called somebody something.',5.4],[.36,'Everyone finds a reason to stand near a door.',3.6],[.52,'Noon.',2.8],[.66,'It was about a horse.',3.6]]},
      {name:'The robbery', date:'1889', beats:[[0,'Four men have read the timetable.',6.4],[.36,'They ride out to meet the train.',5],[.60,'They have brought rather too much dynamite.',3.8],[.80,'The gold was on the next one.',5]]},
      {name:'The ghost town', date:'1931', beats:[[0,'The gold stopped. Then the train stopped.',6.4],[.34,'It rains once.',5.4],[.62,'The wind still goes down to the saloon.',3.8]]},
      {name:'The film', date:'today', beats:[[0,'Somebody turns the lights on.',4.8],[.42,'New paint, but only on the front.',3.8],[.72,'Noon again.',2.8],[.85,'Take two.',3.2]]}
    ]},
  arctic: {name:'Arctic', calm:true, yearSeconds:144, near:2.8, spans:[['Building the station',0,.42,null,0,0],['Sled season',0,.08],['The ice breaks up',.08,.19],['Midnight sun',.19,.39],['The supply ship',.39,.55],['The sea freezes',.55,.66],['The last sunset',.66,.70],['Polar night',.70,.92],['The sun comes back',.92,1]]},
  egypt: {name:'Egypt', wet:[[5.70,5.95]], yearSeconds:45, near:2.8, chapters:[['The river',0,.30,12],['The pyramid',1,.50,13],['The burial',2,.36,11],['The robbers',3,.12,3.5],['The flood',4,.56,12],['The sand',5,.52,10],['The diggers',6,.70,12],['The visitors',7,.16,22]],
    ages:[
      {name:'The river', date:'3000 BC', beats:[[0,'There is a river. Everything else is sand.',7.2],[.40,'Once a year it leaves its bed and lies down in the fields.',5.4],[.82,'It gives them back better than before.',5.4]]},
      {name:'The pyramid', date:'2560 BC', beats:[[0,'A man would like to be remembered.',6],[.24,'Two million stones. They are on the fourth.',5],[.74,'It takes twenty years. He asks if it could be taller.',5.6]]},
      {name:'The burial', date:'2540 BC', beats:[[0,'It is finished, and so is he.',6.4],[.22,'They carry him to the side where the sun goes down.',4.8],[.62,'His son would like one too.',6.4]]},
      {name:'The robbers', date:'1100 BC', beats:[[0,'They know where the door is. Their grandfather closed it.',3.8],[.30,'In the morning nobody has seen anything.',6],[.68,'The priests count what is left. It does not take long.',5]]},
      {name:'The flood', date:'30 BC', beats:[[0,'New kings, new languages. The river does not notice.',6.6],[.30,'It comes in the same week as ever.',5.2],[.72,'To these people the pyramids are already ancient.',6.6]]},
      {name:'The sand', date:'1350', beats:[[0,'The sand takes what nobody sweeps.',5.4],[.32,'The city needs stone. Here is some, already cut.',5.4],[.70,'It rains. The sphinx has not felt that for years.',4.4]]},
      {name:'The diggers', date:'1922', beats:[[0,'Five winters of digging, and four pots.',5.4],[.36,'Somebody trips over a step.',3.8],[.62,'Can you see anything? Yes.',3]]},
      {name:'The visitors', date:'today', beats:[[0,'At night they light it up, in case anyone misses it.',6],[.42,'Balloons at five, coaches at nine.',6.6],[.76,'He is remembered.',7.2]]}
    ]},
  islands: {name:'Islands', wet:[[.632,.712]], yearSeconds:144, near:2.8, spans:[['The islands rise',0,.42,null,0,0],['Lantern night',.315,.400,[19.5,4.5]],['The dragon',.42,.56],['Blossom',.05,.21],['The storm',.632,.712],['Snow above the clouds',.77,1],['Red leaves',.56,.632],['Airship weather',0,1]]},
  station: {name:'Orbit', calm:true, yearSeconds:144, near:2.8, spans:[['Building the ring',.10,.84,null,0,0],['Party on the ring',.825,.90,[18.5,5]],['Aurora below',.62,.82,[19,5]],['Asteroids',.41,.55],['The freighter',.18,.35],['Walk outside',.06,.18],['Quiet orbit',0,1]]},
  venice: {name:'Venice', wet:[[.600,.695]], yearSeconds:144, near:2.8, spans:[['The city rises',0,.46,null,0,0],['Carnival',.90,1],['The regatta',.505,.578],['High water',.64,.73],['Autumn rain',.60,.64],['Fog on the lagoon',.73,.815],['Lamps on the water',0,1,[19.5,5]],['Gondola season',0,.505]]},
  park: {name:'Fairground', wet:[[.590,.672]], yearSeconds:144, near:2.8, spans:[['Building the rides',0,.50,null,0,0],['Neon night',.12,.64,[19.5,5]],['Rain on the rides',.60,.66],['Opening day',.06,.16],['Closed for winter',.72,.80],['Snow on the wheel',.80,1],['Last days of the season',.52,.60],['The season',0,1]]},
  mars: {name:'Mars', wet:[[5.52,5.78]], yearSeconds:45, chapters:[['Landing',0,.17,9],['First crew',1,.60,18],['Dust storm',2,.55,13],['Under glass',3,.90,20.5],['Launch',4,.535,20],['First rain',5,.64,14],['Green Mars',6,.80,10],['Open water',7,.60,10]],
    ages:[
      {name:'The landing', date:'2039', beats:[[0,'Four billion quiet years. Then a light in the sky.',7.4],[.31,'It lands. Nothing answers.',5],[.55,'A small rover drives in circles, and sends home pictures of stones.',4.4]]},
      {name:'The first crew', date:'2046', beats:[[0,'Four people, three cabins, and nobody else for millions of miles.',6],[.40,'They build their own power, panel by panel.',5.2],[.70,'Sunsets here are blue.',7]]},
      {name:'The storm', date:'2058', beats:[[0,'The first harvest: eleven potatoes and one tomato.',4.8],[.34,'Then the horizon disappears.',7.6],[.80,'The panels need sweeping. The tomato is fine.',5]]},
      {name:'Under glass', date:'2090', beats:[[0,'They have air now, but only on the inside.',6.4],[.45,'A town, a park, a dome full of corn.',5.4],[.75,'Children are born who have never seen rain.',5]]},
      {name:'The port', date:'2140', beats:[[0,'Ships come every other year.',6],[.38,'And some people go back, to see what an ocean looks like.',7.8],[.75,'Most of them return.',6.4]]},
      {name:'The first rain', date:'2410', beats:[[0,'For three centuries they have been warming the ice.',7],[.50,'It rains. Everyone stands at the glass and says nothing.',5.6],[.80,'In the morning the old crater holds water.',5.4]]},
      {name:'Green Mars', date:'2800', beats:[[0,'Moss first, then grass, then trees with long thin shadows.',6.8],[.55,'Someone opens a door and leaves it open.',6]]},
      {name:'Open water', date:'3200', beats:[[0,'There is wind on the lake.',6],[.35,'A family walks along the shore without helmets.',4.4],[.70,'The little lander is still here. Somebody dusts it on Sundays.',5.6]]}
    ]},
  reef: {name:'Reef', calm:true, near:3.2, spans:[['Young reef',0,.30,null,0,0],['Spawning night',.19,.235,[18.5,5.5]],['Bleaching',.45,.64,null,1],['Jellyfish night',.64,.97,[18,5.7]],
    ['Recovery',.64,.80,null,1],['Coral growth',.30,1,null,0,0],['Coral growth',0,.30,null,1,1],['The dive',0,.435,[6.2,17.8]]]},
  undergrowth: {name:'Undergrowth', calm:true, wet:[[.515,.58]], near:2.6, spans:[['First sprouts',0,.28,null,0,0],['In the rain',.522,.573],['Glowing night',.33,.77,[19.8,4.2]],['Winter sleep',.80,1],
    ['Mushroom season',.573,.77],['Beetle duel',.28,.51,[5,20]],['Leaf cutters',.09,.28]]},
  // inside: the camera stands in a room. far: how far back it may step. lens: focal length, as LENS in the shader.
  // Beats may also turn the camera: distance, yaw, pitch. Yaw .62 looks from the entrance to the altar.
  maya: {name:'Lost temple', calm:true, inside:true, lens:1.75, wet:[[3.52,3.72]], yearSeconds:45, near:.7, far:3.6, chapters:[['The builders',0,.45,10],['The golden idol',1,.50,20],['The sealing',2,.10,18],['The jungle',3,.85,10.5],['Lost expedition',4,.52,16],['The professor',5,.44,21],['The boulder',6,.50,15],['What he missed',7,.80,12]],
    ages:[
      {name:'The builders', date:'about 680', beats:[[0,'They raise a mountain, and leave a room in the middle of it.',3.2,.95,.10],[.45,'Nobody outside knows why it needs so many holes in the walls.',3.4,.40,.04]]},
      {name:'The golden idol', date:'about 690', beats:[[0,'It arrives by torchlight, on the shoulders of a priest.',2.0,3.10,.12],[.36,'Four priests, one god, and a bridge for one.',1.55,1.65,.22],[.66,'It is no bigger than a loaf of bread. Nobody turns their back on it.',1.7,.95,.14]]},
      {name:'The sealing', date:'about 700', beats:[[0,'The king is laid in jade, in a room with a door that only closes.',1.35,2.19,.24],[.25,'The last ones out sharpen the spikes.',1.15,.27,.95],[.52,'Then the torches go out, for twelve hundred years.',3.4,.62,.04]]},
      {name:'The jungle', date:'about 1500', beats:[[0,'The roof gives way first. The forest reaches in.',3.3,.80,-.16],[.28,'New tenants arrive. Most of them have too many legs, or none.',1.5,1.35,.10],[.52,'It rains into the chasm. Down there, something moves house.',3.2,.45,.10]]},
      {name:'The lost expedition', date:'1893', beats:[[0,'Two men find the way in by accident.',1.9,3.10,.12],[.24,'They have one good map and one good rope.',1.7,1.05,.20],[.46,'The bridge was not on the map.',1.6,1.60,.34],[.74,'One of them goes home. He never says what happened.',3.3,.62,.06]]},
      {name:'The professor', date:'1936', beats:[[0,'This one brings a hat.',1.7,3.10,.12],[.18,'He reads the floor before he walks on it. Mostly.',1.6,1.15,.24],[.41,'Snakes. Of course there are snakes.',1.45,1.45,.46],[.64,'And there it is.',1.5,.85,.12]]},
      {name:'The escape', date:'ten minutes later', beats:[[0,'A bag of sand, about the right weight.',1.0,.95,.20],[.155,'It is not the right weight.',2.2,.62,.06],[.31,'The builders thought of everything.',1.5,.05,.14],[.68,'He makes it out. The door does not open again.',2.9,3.30,.10]]},
      {name:'What he missed', date:'today', beats:[[0,'His idol is in a museum, behind glass. It is brass.',3.3,.62,.04],[.33,'The altar has a new owner.',1.3,.95,.26],[.58,'The real one is still here, behind a door that only opens when nobody is looking.',1.25,2.19,.24]]}
    ]},
  city: {name:'City', wet:[[6.36,6.80]], yearSeconds:45, chapters:[['The farm',0,.50,10],['Market day',1,.60,11],['The old town',2,.60,19.6],['Factories',3,.60,17],['Motor cars',4,.60,20],['Glass towers',5,.60,10],['Neon rain',6,.58,22],['The forest',7,.80,9]],
    ages:[
      {name:'The farm', date:'1180', beats:[[0,'A farmer plants an acorn in the middle of a field.',5],[.40,'The mill turns, the wheat grows, and the acorn is now a problem for the plough.',6.4]]},
      {name:'The market', date:'1420', beats:[[0,'Two roads meet beside the young oak, so a market starts there.',6],[.40,'They build a church. It takes longer than planned.',4.8],[.70,'Some things about this place will never change.',5.6]]},
      {name:'The old town', date:'1690', beats:[[0,'Stone houses, a fountain, and cobbles that ruin every wheel.',5.8],[.45,'In the evening the windows glow, one after another.',4.8]]},
      {name:'The factories', date:'1875', beats:[[0,'The chimneys grow faster than the oak ever did.',6.6],[.35,'The washing dries grey. The clock on the tower runs the shifts.',5.4],[.72,'Somebody proposes to cut down the tree. Nobody does it.',4.8]]},
      {name:'The motor age', date:'1932', beats:[[0,'Now everybody is in a hurry.',5.6],[.45,'Underneath the street, the first trains.',7.6]]},
      {name:'The glass towers', date:'1988', beats:[[0,'The town looks up.',7.2],[.50,'From the fortieth floor, the oak is a green dot.',5.6]]},
      {name:'Neon', date:'2090', beats:[[0,'The sky is for traffic, and the ground is for rain.',7],[.38,'It rains for a week. The puddles are the prettiest part of town.',5],[.80,'Then, one by one, the lights go out.',7.6]]},
      {name:'The forest', date:'2600', beats:[[0,'Nobody remembers who left last.',7],[.40,'The oak has children everywhere.',5.6],[.75,'Two deer sleep where the market was.',4.4]]}
    ]},
  // In the saga each `year` stands for an age of about a century. Beats are [season, caption, camera distance].
  saga: {name:'Saga', wet:[[3.30,3.68]], yearSeconds:45, chapters:[['Landing',0,.17,9],['First raid',1,.53,21.5],['Revenge',2,.53,19.2],['Valley battle',3,.49,11],['Siege',4,.53,20.6],['Black winter',5,.90,12.5],['Cannons',6,.52,9.5],['Union',7,.55,20.8]],
    ages:[
      {name:'The landing', date:'about 790', beats:[[0,'Hrafn and Sigrun, brother and sister, sail up the fjord with three ships.',5.6],[.2,'They quarrel over the valley. He takes the west hill, she takes the east.',7.4],[.45,'Two camps become two halls: Hrafnheim in blue, Solvarg in red.',7.4]]},
      {name:'The first raid', date:'about 880', beats:[[0,'Palisades go up. The valley between them belongs to nobody.',7.2],[.22,'Hrafnheim marches east at harvest time.',5.2],[.42,'Solvarg burns.',4.2],[.7,'The raiders go home rich. The east counts its dead and remembers.',6.4]]},
      {name:'Revenge', date:'about 990', beats:[[0,'Both kingdoms raise great timber halls.',7],[.22,'A century later, Solvarg returns the visit.',5.2],[.42,'Now Hrafnheim burns.',4.2],[.7,'Both agree on one thing: wood is not enough.',6.6]]},
      {name:'The battle of the valley', date:'about 1130', beats:[[0,'Stone walls, stone keeps, and larger armies than ever.',7],[.22,'Every shield in the mountains meets in the valley.',5],[.40,'They fight in the rain, under the arrows.',3.9],[.62,'Nobody wins. The ravens do.',5]]},
      {name:'The siege of Solvarg', date:'about 1260', beats:[[0,'The castles grow taller and the forests thinner.',7],[.22,'Hrafnheim drags two trebuchets across the valley.',5],[.42,'Burning stones break the keep of Solvarg.',4.4],[.68,'The walls fall, but the hill holds.',6]]},
      {name:'The black winter', date:'about 1350', beats:[[0,'Then comes a winter that does not end.',6.6],[.35,'Plague and hunger empty both hills. No army marches.',4.8],[.7,'For the first time, the two kingdoms share something.',6.4]]},
      {name:'The cannons', date:'about 1560', beats:[[0,'The few who are left rebuild, and buy gunpowder.',7],[.22,'Old hatred, new weapons.',5],[.42,'In one morning the guns ruin what centuries built.',4.2],[.66,'Two broken towers look at each other across the smoke.',6.6]]},
      {name:'The union', date:'about 1720', beats:[[0,'Grass covers the battlefield. Nobody has an army any more.',7],[.1,'Families from both hills build one town in the valley.',5.2],[.3,'Ships return to the fjord, and a bonfire is lit for a feast.',4.4],[.7,'The banners now share one colour, and the ruins belong to the ivy.',7.4]]},
    ]},
};
// Looks restyle any scene in the post pass. Each is only a list of settings; anything
// left out is 0 (contrast, saturation and colours have the defaults below).
const LOOKS = {
  natural:  {name:'Natural'},
  cinema:   {name:'Cinema', uBloom:.24, uContrast:.45, uSaturation:1.12, uDuo:.16, uDark:[.02,.13,.20], uLight:[1,.88,.68], uChroma:.030, uGrain:.045, uVignette:.40},
  storybook:{name:'Storybook', uPaint:5.5, uSaturation:1.22, uWarmth:.05, uLift:.10, uBloom:.10, uInk:.62, uInkWidth:1.5, uInkColor:[.20,.11,.09], uPaper:.55, uPaperColor:[1,.965,.90]},
  engraving:{name:'Engraving', uSaturation:.55, uLift:.42, uDuo:.60, uDark:[.60,.50,.38], uLight:[1,.96,.86], uHatch:.82, uInk:.95, uInkWidth:1.7, uInkColor:[.12,.085,.07], uPaper:.8, uPaperColor:[1,.96,.87], uVignette:.15},
  woodblock:{name:'Woodblock', uPaint:4, uSteps:5, uSaturation:1.15, uLift:.16, uDuo:.34, uDark:[.07,.13,.29], uLight:[.98,.91,.76], uInk:.95, uInkWidth:2.3, uInkColor:[.055,.075,.17], uPaper:.75, uPaperColor:[1,.955,.86]},
  riso:     {name:'Riso print', uLift:.36, uContrast:.3, uDots:1, uInk:.55, uInkWidth:1.6, uInkColor:[.10,.22,.50], uPaper:.5, uPaperColor:[.98,.95,.87]},
  pixel:    {name:'Pixel art', uPixel:3.4, uSaturation:1.30, uContrast:.35, uInk:.55, uInkColor:[.07,.06,.13]},
};
const LOOK_DEFAULTS = {uContrast:0, uSaturation:1, uWarmth:0, uLift:0, uBloom:0, uDuo:0, uChroma:0, uGrain:0, uVignette:0, uInk:0, uInkWidth:1.5, uPaint:0, uSteps:0, uHatch:0, uDots:0, uPixel:0, uPaper:0,
  uInkColor:[0,0,0], uPaperColor:[1,1,1], uDark:[0,0,0], uLight:[1,1,1]};
let scene = 'village';

// One timeline position drives scene age, day/night and shader animation time.
// Chapter bookmarks set their own day phase, then both clocks advance together.
// Effects, 0..1. All of them work on linear light from the shade pass.
const FX = {on:true, aa:true, bloom:.5, dof:.5, sharp:.5, vignette:.5, sky:true};
// Where a scene opens, on page load and after a switch: the second autumn of a yearly scene, the very beginning of a
// story, which is told aloud. A story begins just before dawn. That hour sets the light of all its chapters.
const opening = () => SCENES[scene].ages ? {age:0, day:.2175} : SCENES[scene].open || {age:1.60, day:.655};
const S = {t:40, ...opening(), timeline:0, dayOffset:0, play:true, speed:1, mode:0, quality:'0', follow:true, look:'natural', fx:{...FX}, yaw:.62, pitch:.47, dist:8.2};
if (matchMedia('(prefers-reduced-motion: reduce)').matches) S.play = false;
let dirty = true;
const wrap = x => x - Math.floor(x);
const yearSeconds = () => SCENES[scene].yearSeconds || YEAR_S;
const YEARS = 3;                           // a yearly scene: built in the first year, full grown by the third
const duration = () => SCENES[scene].ages?.length || YEARS;
let timelineScene = null;
let untold = true;                         // the scene has played from its opening, and nobody has heard it yet
function applyTimeline(){
  const n = duration();
  S.timeline = Math.max(0, Math.min(n, S.timeline));
  S.age = Math.min(S.timeline, n - 1e-4);
  S.day = wrap(S.dayOffset + S.timeline*yearSeconds()/DAY_S);
  S.t = S.timeline*yearSeconds();
}
function syncTimelineScene(){
  if (timelineScene === scene) return;
  S.timeline = Math.max(0, Math.min(duration() - 1e-4, S.age));
  S.dayOffset = wrap(S.day - S.timeline*yearSeconds()/DAY_S);
  timelineScene = scene; applyTimeline();
}
const step = dt => {
  S.timeline += dt/yearSeconds();
  if (S.timeline >= duration()){ S.timeline = duration(); S.play = false; }
  applyTimeline(); dirty = true;
};
$('scenes').innerHTML = Object.entries(SCENES).map(([k, s]) => `<button type="button" class="dropdown-item" role="menuitem" id="go-${k}">${s.name}</button>`).join('');
const closest = () => SCENES[scene].near ?? (SCENES[scene].ages ? 3.6 : 5), farthest = () => SCENES[scene].far ?? 16;
const reach = d => SCENES[scene].inside ? Math.min(farthest(), Math.max(closest(), d)) : d;
// Rooms and tables are looked at differently, so each keeps its own view.
const VIEWS = {table: null, room: {yaw:.62, pitch:.05, dist:3.3}};
let place = 'table';
function enter(){
  const next = SCENES[scene].inside ? 'room' : 'table'; if (next === place) return;
  VIEWS[place] = {yaw: S.yaw, pitch: S.pitch, dist: S.dist}; Object.assign(S, VIEWS[next]); place = next;
}
let chapterSegments = [];
// Walks the timeline and merges equal neighbours. A stretch with no span has no name.
function spanSegments(spans, limit){
  const out = [], n = 1000*limit;
  for (let i = 0; i < n; i++){
    const at = (i + .5)/1000, s = wrap(at), h = wrap(S.dayOffset + at*yearSeconds()/DAY_S)*24;
    const name = spans.find(([, a, b, hours, first = 0, last = limit]) => s >= a && s < b && at >= first && at < last + 1
      && (!hours || (hours[0] < hours[1] ? h >= hours[0] && h < hours[1] : h >= hours[0] || h < hours[1])))?.[0] || '';
    if (out.at(-1)?.name === name) out.at(-1).end = (i + 1)/1000; else out.push({name, start: i/1000, end: (i + 1)/1000});
  }
  return out;
}
function buildTimelineSegments(){
  const limit = duration();
  const {spans, chapters} = SCENES[scene];
  chapterSegments = spans ? spanSegments(spans, limit) : chapters.map(([name, age]) => ({name, start: age, end: age + 1}));
  $('timelineSegments').innerHTML = chapterSegments.map((segment, i) =>
    `<span class="timeline-segment ${segment.name ? `segment-${i % 4}` : 'segment-none'}" style="flex-grow:${Math.max(segment.end - segment.start, .001)}"></span>`).join('');
}
function showChapterAtPointer(e){
  if (!chapterSegments.length) return;
  const bar = $('timelineSegments'), rect = bar.getBoundingClientRect();
  const p = Math.max(0, Math.min(1, (e.clientX - rect.left)/Math.max(rect.width, 1)))*duration();
  const index = chapterSegments.findIndex((segment, i) => p >= segment.start && (p < segment.end || i === chapterSegments.length - 1));
  const segment = chapterSegments[Math.max(0, index)];
  const tooltip = $('timelineTooltip');
  if (!segment.name){ tooltip.hidden = true; return; }
  tooltip.textContent = segment.name;
  tooltip.style.left = `${((segment.start + segment.end)*.5/duration())*100}%`;
  tooltip.hidden = false;
}
function chapters(){
  enter(); syncTimelineScene(); buildTimelineSegments();
  const tale = SCENES[scene].ages;
  $('tale').hidden = $('follow').hidden = !tale;
  $('timeline').max = duration(); $('timeline').step = tale ? '.002' : '.001';
  if (S.dist < closest()) S.dist = 8.2;
  $('sceneToggle').textContent = SCENES[scene].name;
  for (const k in SCENES) $('go-' + k).setAttribute('aria-pressed', k === scene);
}

const beat = () => { const a = SCENES[scene].ages, s = wrap(S.age); return a[Math.min(Math.floor(S.age), a.length - 1)].beats.findLast(b => b[0] <= s); };
// Eases the camera towards the current beat. Zooming by hand switches it off.
function follow(dt){
  if (!SCENES[scene].ages || !S.follow) return;
  const [,, dist, yaw = S.yaw, pitch = S.pitch] = beat(), gap = dist - S.dist, tilt = pitch - S.pitch;
  const turn = yaw === S.yaw ? 0 : wrap((yaw - S.yaw)/TAU + .5)*TAU - Math.PI, k = 1 - Math.exp(-dt/900);      // the short way round
  if (Math.max(Math.abs(gap), Math.abs(turn), Math.abs(tilt)) < .004) return;
  S.dist += gap*k; S.yaw += turn*k; S.pitch += tilt*k; dirty = true;
}
// What is in the sky now: fireworks, rainbow, shooting stars, each 0..1. Nights here are the
// same for every scene; the shaders' own nights differ by an hour or two at most.
const ramp = (a, b, x) => { x = Math.min(1, Math.max(0, (x - a)/(b - a))); return x*x*(3 - 2*x); };
const night = () => 1 - ramp(-.2, .22, Math.sin((S.day*24 - 6)/12*Math.PI));
const clockOf = () => SCENES[scene].ages ? S.age : wrap(S.age);
const raining = () => Math.max(0, ...(SCENES[scene].wet || []).map(([a, b]) => ramp(a, a + .02, clockOf())*(1 - ramp(b - .02, b, clockOf()))));
function events(){
  const c = SCENES[scene], x = clockOf(), n = night(), own = scene === 'oasis' || scene === 'mars', wide = c.ages ? 2 : 1;
  return [c.ages || c.calm ? 0 : ramp(.826, .832, x)*(1 - ramp(.850, .860, x))*ramp(.6, .95, n),
    Math.max(0, ...(c.calm ? [] : c.wet || []).map(([, b]) => ramp(b - .012, b + .008, x)*(1 - ramp(b + .04*wide, b + .08*wide, x))))*(1 - ramp(0, .3, n)),
    own || c.calm ? 0 : ramp(.8, 1, n)*(1 - raining())];
}
let drag = null;                            // the slider being held is not overwritten
function syncPlaybackButton(){
  const path = $('playIcon').firstElementChild;
  path.setAttribute('d', S.play ? 'M8 5v14M16 5v14' : 'm8 5 12 7-12 7z');
  path.setAttribute('fill', S.play ? 'none' : 'currentColor');
  $('play').setAttribute('aria-label', S.play ? 'Pause' : 'Play'); $('play').title = S.play ? 'Pause' : 'Play';
}
function ui(){
  const s = wrap(S.age), d = new Date(START + Math.min(364, Math.floor(s*365))*864e5), h = Math.floor(S.day*24), m = Math.floor(S.day*1440 % 60);
  $('when').textContent = `Year ${Math.floor(S.age) + 1}, ${d.getUTCDate()} ${d.toLocaleString('en', {month:'long', timeZone:'UTC'})}, ${h}:${String(m).padStart(2, '0')}`;
  const tale = SCENES[scene].ages;
  if (tale){
    const g = tale[Math.min(Math.floor(S.age), tale.length - 1)], text = beat()[1];
    $('when').textContent = `${g.name}, ${g.date} · ${h}:${String(m).padStart(2, '0')}`;
    if ($('tale').textContent !== text) $('tale').textContent = text;
  }
  if (drag !== 'timeline') $('timeline').value = S.timeline;
  $('timeline').max = duration();
  $('follow').setAttribute('aria-pressed', S.follow);
  $('follow').setAttribute('aria-label', S.follow ? 'Stop following story' : 'Follow story');
  $('follow').title = S.follow ? 'Stop following story' : 'Follow story';
  for (const k in FX){ const e = $('fx-' + k); if (e.type === 'checkbox') e.checked = S.fx[k]; else e.value = S.fx[k]*100; e.disabled = k !== 'on' && !S.fx.on; }
  $('fxOpen').setAttribute('aria-pressed', S.fx.on);
  const lookLabel = LOOKS[S.look]?.name || LOOKS.natural.name;
  $('lookValue').textContent = lookLabel; $('lookToggle').setAttribute('aria-label', `Look: ${lookLabel}`); $('lookToggle').title = `Look: ${lookLabel}`;
  for (const option of document.querySelectorAll('[data-look-mode]')) option.setAttribute('aria-pressed', option.dataset.lookMode === S.look);
  const viewLabel = ['Beauty', 'March steps', 'Normals', 'Materials'][S.mode] || 'Beauty';
  $('viewValue').textContent = viewLabel; $('viewToggle').setAttribute('aria-label', `View: ${viewLabel}`); $('viewToggle').title = `View: ${viewLabel}`;
  for (const option of document.querySelectorAll('[data-view-mode]')) option.setAttribute('aria-pressed', Number(option.dataset.viewMode) === S.mode);
  const qualityLabel = ({'0':'Auto', '0.4':'Low', '0.65':'Medium', '1':'Full'})[S.quality] || 'Auto';
  $('qualityValue').textContent = qualityLabel; $('qualityToggle').setAttribute('aria-label', `Quality: ${qualityLabel}`); $('qualityToggle').title = `Quality: ${qualityLabel}`;
  for (const option of document.querySelectorAll('[data-quality-mode]')) option.setAttribute('aria-pressed', option.dataset.qualityMode === S.quality);
  syncPlaybackButton();
  const speedText = `${Number(S.speed.toFixed(2))}x`;
  $('speedToggle').textContent = speedText; $('speedValue').textContent = speedText; $('speed').value = S.speed;
  for (const option of document.querySelectorAll('[data-speed]')) option.setAttribute('aria-pressed', Number(option.dataset.speed) === S.speed);
}
$('timeline').oninput = e => { untold = false; S.timeline = +e.target.value; applyTimeline(); dirty = true; };
$('timelineTrack').onpointermove = showChapterAtPointer;
$('timelineTrack').onpointerleave = () => { $('timelineTooltip').hidden = true; };
const seekYear = delta => {
  untold = false;
  S.timeline += delta; applyTimeline();
  if (S.timeline >= duration()) S.play = false; syncPlaybackButton(); dirty = true;
};
$('seekBack').onclick = () => seekYear(-1); $('seekForward').onclick = () => seekYear(1);
$('timeline').onpointerdown = () => drag = 'timeline'; $('timeline').onpointerup = $('timeline').onpointercancel = () => drag = null;
$('play').onclick = () => { if (!S.play && S.timeline >= duration()) { S.timeline = 0; applyTimeline(); } S.play = !S.play; syncPlaybackButton(); dirty = true; };
$('follow').onclick = () => { S.follow = !S.follow; dirty = true; };
$('speed').oninput = e => { S.speed = +e.target.value; dirty = true; };
for (const option of document.querySelectorAll('[data-speed]')) option.onclick = () => { S.speed = Number(option.dataset.speed); dirty = true; };
for (const option of document.querySelectorAll('[data-look-mode]')) option.onclick = () => { S.look = option.dataset.lookMode; dirty = true; };
for (const k in FX) $('fx-' + k).oninput = e => { S.fx[k] = e.target.type === 'checkbox' ? e.target.checked : e.target.value/100; dirty = true; };
$('fxReset').onclick = () => { S.fx = {...FX}; dirty = true; };
$('fxOpen').onclick = () => { $('fx').hidden = !$('fx').hidden; $('fxOpen').setAttribute('aria-expanded', !$('fx').hidden); };
for (const option of document.querySelectorAll('[data-view-mode]')) option.onclick = () => { S.mode = Number(option.dataset.viewMode); dirty = true; };
for (const option of document.querySelectorAll('[data-quality-mode]')) option.onclick = () => { S.quality = option.dataset.qualityMode; dirty = true; };
for (const k in SCENES) $('go-' + k).onclick = () => { $('sceneToggle').click(); if (k !== scene) location.hash = k; };
$('panel').onsubmit = e => e.preventDefault();
const sources = {}, source = k => sources[k];      // filled by load()

// ---- Camera ----
const cv = $('view'), pts = new Map();
const look = (dx, dy) => { const room = SCENES[scene].inside; if (room) S.follow = false; S.yaw -= dx; S.pitch = Math.min(1.35, Math.max(room ? -.9 : .06, S.pitch + dy)); dirty = true; };
const zoom = k => { S.follow = false; S.dist = Math.min(farthest(), Math.max(closest(), S.dist*k)); dirty = true; };
let press = null;                           // where a click began; null once it became a drag
cv.onpointerdown = e => { cv.setPointerCapture(e.pointerId); pts.set(e.pointerId, [e.clientX, e.clientY]); if (photo) photo.pan = e.button > 0; press = pts.size === 1 && e.button === 0 ? [e.clientX, e.clientY] : null; };
cv.onpointermove = e => {
  const p = pts.get(e.pointerId); if (!p) return;
  if (press){ if (Math.hypot(e.clientX - press[0], e.clientY - press[1]) < 5) return; press = null; }
  if (photo) movePhoto(e, p);
  else if (pts.size === 1) look((e.clientX - p[0])*.006, (e.clientY - p[1])*.005);
  else { const o = [...pts].find(([id]) => id !== e.pointerId)[1], was = Math.hypot(p[0]-o[0], p[1]-o[1]), now = Math.hypot(e.clientX-o[0], e.clientY-o[1]); if (now > 5) zoom(was/now); }
  pts.set(e.pointerId, [e.clientX, e.clientY]);
};
cv.onpointerup = cv.onpointercancel = e => { pts.delete(e.pointerId); if (press && e.type === 'pointerup'){ if (photo) focusAt(e.clientX, e.clientY); else pick(e.clientX, e.clientY, e.shiftKey || e.ctrlKey || e.metaKey); } press = null; };
cv.oncontextmenu = e => { if (photo) e.preventDefault(); };
cv.addEventListener('wheel', e => { e.preventDefault(); if (photo) setLens(photo.lens*Math.exp(-e.deltaY*.001)); else zoom(Math.exp(e.deltaY*.001)); }, {passive:false});
addEventListener('keydown', e => {
  if (photo) return photoKey(e);
  if (e.target !== cv && e.target !== document.body) return;
  const k = {ArrowLeft:[.08,0], ArrowRight:[-.08,0], ArrowUp:[0,.06], ArrowDown:[0,-.06]}[e.key];
  if (e.key === 'l' && !e.ctrlKey && !e.metaKey && !e.altKey){ const a = Object.keys(LOOKS); S.look = a[(a.indexOf(S.look) + 1) % a.length]; dirty = true; }
  else if (e.key === 'e' && !e.ctrlKey && !e.metaKey && !e.altKey){ S.fx.on = !S.fx.on; dirty = true; }
  else if (e.key === 'Escape' && picked.length) choose([]);
  else if (e.key === 'p' && !e.ctrlKey && !e.metaKey && !e.altKey) enterPhoto();
  else if (k) look(...k); else if (e.key === ' ') $('play').click(); else return;
  e.preventDefault();
});

// ---- GL ----
const gl = cv.getContext('webgl2', {antialias:false, alpha:false, powerPreference:'high-performance'});
const VS = `#version 300 es
void main(){ gl_Position = vec4(vec2(gl_VertexID & 1, gl_VertexID >> 1)*4. - 1., 0., 1.); }`;
const HEAD = `#version 300 es
precision highp float; precision highp int;
`;
// Passes: 0 clock, 1 cone, 2 trace, 3 shade; 4 traces and shades in one, for GPUs
// that cannot render to float textures.
const TILE = 8, ROWS = 64;
const TARGET = ROWS - 1;                    // this clock row holds the camera target
const passHead = n => `#define DIORAMARCH_HOST
#define PASS ${n}
#define CONE_TILE ${TILE}
uniform vec2 uRes, uJitter, uShot; uniform vec3 uClock, uCam; uniform vec4 uAim; uniform int uView;
uniform highp sampler2D uCone, uTrace;
#define ZOOM uShot.x
#define AIM(target) if (uAim.w > .5) target = uAim.xyz;
#define TILT(right, up) { float c = cos(uShot.y), s = sin(uShot.y); vec3 a = right; right = c*a + s*up; up = c*up - s*a; }
#define REACH(ro, dist) (uAim.w > .5 ? max(length(ro), 4.2) : dist)
${n ? `layout(std140) uniform Clock { vec4 uClockRow[${ROWS}]; };\nout vec4 outColor;` : 'flat out vec4 vRow;'}
`;
const MAIN = [`setClock(uClock.x, uClock.y, uClock.z); vec3 aim = cameraTarget(uCam.z); AIM(aim) vRow = gl_VertexID == ${TARGET} ? vec4(aim, 0.) : clockRow(gl_VertexID); gl_Position = vec4(0., 0., 0., 1.); gl_PointSize = 1.;`,
  'loadClock(); outColor = vec4(coneStart(floor(gl_FragCoord.xy), uRes, uCam));',
  'loadClock(); outColor = trace(gl_FragCoord.xy + uJitter, uRes, uCam);',
  'loadClock(); outColor = render(gl_FragCoord.xy + uJitter, uRes, uCam);'];
MAIN[4] = MAIN[3];
// A scene with walls needs the whole camera to place its target, not only the distance.
const passSource = (n, src) => HEAD + passHead(n) + src + `\nvoid main(){ ${src.includes('cameraTarget(vec3 cam)') ? MAIN[n].replace('cameraTarget(uCam.z)', 'cameraTarget(uCam)') : MAIN[n]} }`;
let progs = {}, prog, post, tex, fbo, coneTex, coneFbo, traceTex, traceFbo, clockBuf, clockWas, tf, chain = {}, bufs = {}, split, tq, pending = [], gpuMs = 0, W = 0, H = 0, ready = false;

function program(fs, vs = VS, capture){
  const p = gl.createProgram(), sh = [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]].map(([k, src]) => { const s = gl.createShader(k); gl.shaderSource(s, src); gl.compileShader(s); gl.attachShader(p, s); return s; });
  if (capture) gl.transformFeedbackVaryings(p, [capture], gl.INTERLEAVED_ATTRIBS);
  gl.linkProgram(p); p.sh = sh; return p;
}
// A scene is one program per pass.
const sceneProgram = src => ({
  clock: program(HEAD + 'void main(){}', passSource(0, src), 'vRow'),
  passes: (split ? [1, 2, 3] : [4]).map(n => program(passSource(n, src))),
});
const each = (s, f) => [s.clock, ...s.passes].forEach(f);
function finishScene(s){
  each(s, finish);
  for (const p of s.passes) gl.uniformBlockBinding(p, gl.getUniformBlockIndex(p, 'Clock'), 0);
  s.done = true;
}
const target = () => { const t = gl.createTexture(), f = gl.createFramebuffer(); return [t, f]; };
function resize(t, f, w, h, inner, format, type, filter){
  gl.bindTexture(gl.TEXTURE_2D, t); gl.bindFramebuffer(gl.FRAMEBUFFER, f);
  gl.texImage2D(gl.TEXTURE_2D, 0, inner, w, h, 0, format, type, null);
  for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, filter], [gl.TEXTURE_MAG_FILTER, filter], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
  gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, t, 0);
}
function finish(p){
  if (gl.getProgramParameter(p, gl.LINK_STATUS)) { p.u = n => p[n] ??= gl.getUniformLocation(p, n); return; }
  throw Error(p.sh.map(s => gl.getShaderInfoLog(s)).join('\n') || gl.getProgramInfoLog(p) || 'link failed');
}
// Buffers of the effect chain, made when first needed and resized with the canvas.
function buffer(name, w, h, hdr = true){
  const b = bufs[name] ??= {at: target()};
  if (b.w !== w || b.h !== h){
    b.w = w; b.h = h; gl.activeTexture(gl.TEXTURE0);
    resize(...b.at, w, h, ...(hdr ? [gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT] : [gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE]), gl.LINEAR);
  }
  return b;
}
// Draws one full-screen pass. inputs: {uniform: texture}, values: {uniform: number or array}
function pass(p, into, w, h, inputs, values = {}){
  gl.useProgram(p); gl.bindFramebuffer(gl.FRAMEBUFFER, into); gl.viewport(0, 0, w, h);
  Object.entries(inputs).forEach(([k, t], i) => { gl.activeTexture(gl.TEXTURE0 + i); gl.bindTexture(gl.TEXTURE_2D, t); gl.uniform1i(p.u(k), i); });
  gl.uniform2f(p.u('uOut'), w, h);
  for (const [k, v] of Object.entries(values)) v.length ? gl[`uniform${v.length}fv`](p.u(k), v) : gl.uniform1f(p.u(k), v);
  gl.drawArrays(gl.TRIANGLES, 0, 3);
}
const CHAIN = ['resolve', 'sky', 'half', 'lens', 'down', 'up', 'develop', 'outline'], LEVELS = 6;
const halton = (i, b) => { let f = 1, r = 0; for (; i > 0; i = Math.floor(i/b)){ f /= b; r += f*(i % b); } return r; };
// seen counts the frames in the history; 0 starts it afresh.
let seen = 0, phase = 0, was = null;
const STILL = 48;                           // a paused picture stops after this many
const inked = () => !S.mode && S.look !== 'natural' && LOOKS[S.look]?.uInk > 0;
// Ink reads raw geometry, which would shimmer under a moving sample point.
const temporal = () => split && S.fx.on && S.fx.aa && !S.mode && !inked();
function init(){
  ready = false; W = H = 0; pending = []; near = mask = null;
  progs = {}; chain = {}; bufs = {}; seen = 0; post = program(HEAD + CHAIN_SOURCES.post);
  split = !!gl.getExtension('EXT_color_buffer_float');
  if (split) for (const k of CHAIN) chain[k] = program(HEAD + `#define ROWS ${ROWS}\n` + CHAIN_SOURCES[k]);
  $('exportToggle').hidden = !split;                      // the export needs float targets too
  $('fxOpen').hidden = !split; if (!split) $('fx').hidden = true;
  [tex, fbo] = target(); [coneTex, coneFbo] = target(); [traceTex, traceFbo] = target();
  tf = gl.createTransformFeedback();
  [clockBuf, clockWas] = [0, 1].map(() => { const b = gl.createBuffer(); gl.bindBuffer(gl.UNIFORM_BUFFER, b); gl.bufferData(gl.UNIFORM_BUFFER, ROWS*16, gl.DYNAMIC_COPY); gl.bindBuffer(gl.UNIFORM_BUFFER, null); return b; });
  tq = gl.getExtension('EXT_disjoint_timer_query_webgl2');
  gl.bindVertexArray(gl.createVertexArray());
  load();
}
// Fetches and compiles a scene the first time it is shown. The clock, camera and settings carry over.
async function load(){
  const k = scene, par = gl.getExtension('KHR_parallel_shader_compile');
  chapters(); ready = false;
  $('msg').textContent = progs[k] ? '' : 'Compiling the shader. The first load can take up to half a minute on some GPUs.';
  if (!sources[k]){
    try { sources[k] = await SCENE_SOURCES[k](); }
    catch (e) { if (k === scene) $('msg').textContent = 'The scene could not be loaded. Check the connection and reload the page.'; console.error(e); return; }
    if (gl.isContextLost() || k !== scene) return;       // another load() has taken over, or will
  }
  const p = progs[k] ??= sceneProgram(source(k));
  const poll = () => {
    if (gl.isContextLost() || k !== scene) return;
    if (par && ![p.clock, ...p.passes].every(q => gl.getProgramParameter(q, par.COMPLETION_STATUS_KHR))) return setTimeout(poll, 50);
    try {
      finishScene(p); finish(post); for (const k in chain) finish(chain[k]);
      if (split){ const r = chain.resolve; gl.uniformBlockBinding(chain.sky, gl.getUniformBlockIndex(chain.sky, 'Clock'), 0); ['Clock', 'Was'].forEach((n, i) => gl.uniformBlockBinding(r, gl.getUniformBlockIndex(r, n), i)); }
      seen = 0; prog = p; $('msg').textContent = ''; ceiling = 1; settle = ema = 0; ready = dirty = true;
    }
    catch (e) { $('msg').textContent = 'The shader did not compile on this GPU.\n' + e.message; console.error(e); }
  };
  setTimeout(poll, p.done ? 0 : 50);
}
const fromHash = () => { const k = location.hash.slice(1); return Object.hasOwn(SCENES, k) ? k : 'village'; };
addEventListener('hashchange', () => {
  const k = fromHash();
  if (k !== scene){
    scene = k; ears?.cut(); ears?.voice.cut();
    Object.assign(S, opening()); timelineScene = null; untold = !ears;      // load() works out the rest
    choose([]); leavePhoto();
    if (gl) load();
  }
});

// Auto quality: prefer the real GPU time; fall back to the frame interval.
let scale = .6, ema = 0, settle = 0, ceiling = 1;
function adapt(dt){
  if (S.quality !== '0') { scale = +S.quality; return; }
  const ms = gpuMs || dt; ema = ema ? ema*.9 + ms*.1 : ms;
  if (++settle < 25) return;
  const slow = gpuMs ? 13 : 22, fast = gpuMs ? 8 : 17.5;
  if (ema > slow && scale > .25){ ceiling = scale; scale = Math.max(.25, scale*Math.max(.6, Math.sqrt(slow*.85/ema))); }
  else if (ema < fast && scale < Math.min(1, ceiling*.95)) scale = Math.min(1, ceiling*.95, scale*1.1);
  else return;
  settle = 0; ema = 0;
}
function pollTimer(){
  while (pending.length && gl.getQueryParameter(pending[0], gl.QUERY_RESULT_AVAILABLE)){
    const q = pending.shift(), ns = gl.getQueryParameter(q, gl.QUERY_RESULT);
    if (!gl.getParameter(tq.GPU_DISJOINT_EXT)) gpuMs = ns/1e6;
    gl.deleteQuery(q);
  }
}
// Runs the clock program that is in use, with its uniforms set, into a buffer.
function captureClock(into){
  gl.bindBufferBase(gl.UNIFORM_BUFFER, 0, null); gl.bindBufferBase(gl.UNIFORM_BUFFER, 1, null);
  gl.bindTransformFeedback(gl.TRANSFORM_FEEDBACK, tf); gl.bindBufferBase(gl.TRANSFORM_FEEDBACK_BUFFER, 0, into);
  gl.enable(gl.RASTERIZER_DISCARD); gl.beginTransformFeedback(gl.POINTS);
  gl.drawArrays(gl.POINTS, 0, ROWS);
  gl.endTransformFeedback(); gl.disable(gl.RASTERIZER_DISCARD);
  gl.bindBufferBase(gl.TRANSFORM_FEEDBACK_BUFFER, 0, null); gl.bindTransformFeedback(gl.TRANSFORM_FEEDBACK, null);
}
// sceneOnly: no jitter, history or effects, and the picture stays in the buffer that bind()
// selects, at scene size. still: nothing moved since the last frame, so keep averaging.
function draw(sc = scale, sceneOnly = false, still = false){
  const dpr = Math.min(devicePixelRatio || 1, 2)*enlarge, w = Math.max(1, Math.round(cv.clientWidth*dpr)), h = Math.max(1, Math.round(cv.clientHeight*dpr));
  if (cv.width !== w || cv.height !== h){ cv.width = w; cv.height = h; seen = 0; }
  const rw = Math.max(1, Math.round(w*sc)), rh = Math.max(1, Math.round(h*sc));
  gl.activeTexture(gl.TEXTURE0);
  const cw = Math.ceil(rw/TILE), ch = Math.ceil(rh/TILE);
  if (rw !== W || rh !== H){
    W = rw; H = rh;
    if (split){
      resize(tex, fbo, W, H, gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT, gl.NEAREST);
      resize(coneTex, coneFbo, cw, ch, gl.R32F, gl.RED, gl.FLOAT, gl.NEAREST);
      resize(traceTex, traceFbo, W, H, gl.RGBA32F, gl.RGBA, gl.FLOAT, gl.NEAREST);
    } else resize(tex, fbo, W, H, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, gl.LINEAR);
  }
  // A jump in time or a cut to another scene has nothing to do with the last frame.
  const {cam, aim, lens, roll} = view(), taa = temporal() && !sceneOnly;
  const cut = !was || was.scene !== scene || Math.abs(was.age - S.age) > .03 || Math.abs(wrap(was.day - S.day + .5) - .5) > .03;
  if (!taa || cut) seen = 0;
  if (!seen) phase = 0;
  const jitter = taa ? [halton(phase % 64 + 1, 2) - .5, halton(phase % 64 + 1, 3) - .5] : [0, 0];
  phase++;

  const q = tq && pending.length < 4 ? gl.createQuery() : null;
  if (q) gl.beginQuery(tq.TIME_ELAPSED_EXT, q);
  const timed = () => { if (q){ gl.endQuery(tq.TIME_ELAPSED_EXT); pending.push(q); } };
  const use = p => {
    gl.useProgram(p);
    gl.uniform2f(p.u('uRes'), W, H); gl.uniform3f(p.u('uClock'), S.t, S.age, S.day); gl.uniform2fv(p.u('uJitter'), jitter);
    gl.uniform3fv(p.u('uCam'), cam); gl.uniform4fv(p.u('uAim'), aim); gl.uniform2f(p.u('uShot'), lens - ownLens(), roll); gl.uniform1i(p.u('uView'), S.mode);
    gl.uniform1i(p.u('uCone'), 1); gl.uniform1i(p.u('uTrace'), 2);
  };
  // Clock: ROWS points, one captured vec4 each, then read back as a uniform block.
  [clockBuf, clockWas] = [clockWas, clockBuf];
  use(prog.clock); captureClock(clockBuf);
  gl.bindBufferBase(gl.UNIFORM_BUFFER, 0, clockBuf); gl.bindBufferBase(gl.UNIFORM_BUFFER, 1, clockWas);
  const targets = split ? [[coneFbo, cw, ch, 1, null], [traceFbo, W, H, 1, coneTex], [fbo, W, H, 2, traceTex]] : [[fbo, W, H, 1, null]];
  targets.forEach(([f, tw, th, unit, input], i) => {
    gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, null);
    gl.activeTexture(gl.TEXTURE2); gl.bindTexture(gl.TEXTURE_2D, null);
    gl.activeTexture(gl.TEXTURE0 + unit); gl.bindTexture(gl.TEXTURE_2D, input);
    gl.bindFramebuffer(gl.FRAMEBUFFER, f); gl.viewport(0, 0, tw, th);
    use(prog.passes[i]); gl.drawArrays(gl.TRIANGLES, 0, 3);
  });

  // Added to the shaded scene, so that the effects treat it like any other light.
  const show = split && S.fx.on && S.fx.sky && !S.mode && !sceneOnly ? events() : [0];
  if (show.some(x => x > .001)){
    let lit = 1;                                         // every burst lights the ground for a moment
    for (let i = 0; i < 5; i++){ const k = wrap(S.t/2.9 + i*.2); if (k > .3) lit += .18*show[0]*Math.exp(-13*(k - .3)); }
    gl.enable(gl.BLEND); gl.blendColor(lit, lit, lit, photo ? cam[2] : S.dist); gl.blendFuncSeparate(gl.ONE, gl.CONSTANT_COLOR, gl.CONSTANT_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
    pass(chain.sky, fbo, W, H, {uTrace: traceTex}, {uJitter: jitter, uCam: cam, uShow: show, uTime: S.t, uFocal: lens, uRoll: roll});
    gl.disable(gl.BLEND);
  }
  shot = {jitter, cam, aim, lens, roll};
  const picture = split ? develop(sceneOnly ? W : w, sceneOnly ? H : h, shot, jitter, taa, still, sceneOnly) : tex;
  was = {scene, age: S.age, day: S.day, shot};
  if (sceneOnly) return timed();                         // tools/check.mjs reads this buffer
  const styled = LOOKS[S.look] && S.look !== 'natural' && !S.mode, style = {...LOOK_DEFAULTS, ...LOOKS[S.look]};
  const mips = styled && style.uBloom > 0;
  gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, picture);
  if (mips) gl.generateMipmap(gl.TEXTURE_2D);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, mips ? gl.LINEAR_MIPMAP_LINEAR : gl.LINEAR);
  gl.useProgram(post);
  gl.uniform1i(post.u('uHasTrace'), split ? 1 : 0); gl.uniform1i(post.u('uFxaa'), S.fx.on && S.fx.aa && !taa && !S.mode ? 1 : 0);
  pass(post, null, w, h, {uTex: picture, uTrace: traceTex}, {uTexel: [1/W, 1/H], uSharp: S.fx.on && !S.mode ? S.fx.sharp : 0,
    uStrength: styled ? 1 : 0, uSeed: Math.floor(S.t*24 % 997), ...(styled ? Object.fromEntries(Object.keys(LOOK_DEFAULTS).map(k => [k, style[k]])) : {})});
  if (split && picked.length && !photo) outline(w, h);
  timed();
}
// The effect chain. Returns the finished picture, before any look.
function develop(w, h, shotNow, jitter, taa, still, plain){
  const then = was?.shot || shotNow, fx = S.fx.on && !S.mode && !plain ? (photo ? {...S.fx, dof: photo.blur} : S.fx) : {bloom: 0, dof: 0, vignette: FX.vignette}, r = chain.resolve;
  const now = buffer(taa && phase & 1 ? 'light1' : 'light0', w, h), old = buffer(taa && phase & 1 ? 'light0' : 'light1', w, h);
  gl.useProgram(r); gl.uniform1i(r.u('uTemporal'), taa ? 1 : 0); gl.uniform1i(r.u('uStill'), still ? 1 : 0);
  pass(r, now.at[1], w, h, {uTex: tex, uHist: old.at[0]}, {uRes: [W, H], uJitter: jitter, uCam: shotNow.cam, uCamWas: then.cam, uFocal: shotNow.lens, uFocalWas: then.lens, uRoll: shotNow.roll, uRollWas: then.roll, uBlend: 1/(seen + 1)});
  // While things move the history is short; a still picture keeps averaging.
  if (taa) seen = still ? seen + 1 : Math.min(seen + 1, 6);
  const hw = Math.ceil(w/2), hh = Math.ceil(h/2), inputs = {uTex: now.at[0], uLens: null, uGlow: null};
  if (fx.bloom || fx.dof){
    const half = buffer('half', hw, hh); pass(chain.half, half.at[1], hw, hh, {uTex: now.at[0]});
    if (fx.dof){ const l = buffer('lens', hw, hh); pass(chain.lens, l.at[1], hw, hh, {uTex: half.at[0]}, {uRadius: fx.dof*.011*h}); inputs.uLens = l.at[0]; }
    if (fx.bloom){
      const chainOf = []; let from = half;
      for (let i = 0; i < LEVELS; i++){
        const b = buffer('glow' + i, Math.max(1, Math.ceil(from.w/2)), Math.max(1, Math.ceil(from.h/2)));
        pass(chain.down, b.at[1], b.w, b.h, {uTex: from.at[0]}, {uCut: i ? 0 : 1.1}); chainOf.push(from = b);
      }
      gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE);
      for (let i = LEVELS - 1; i > 0; i--) pass(chain.up, chainOf[i - 1].at[1], chainOf[i - 1].w, chainOf[i - 1].h, {uTex: chainOf[i].at[0]});
      gl.disable(gl.BLEND); inputs.uGlow = chainOf[0].at[0];
    }
  }
  const out = buffer('picture', w, h, false), d = chain.develop;
  gl.useProgram(d); gl.uniform1i(d.u('uRaw'), S.mode ? 1 : 0);
  pass(d, out.at[1], w, h, inputs, {uLensOn: fx.dof ? 1 : 0, uBloom: fx.bloom*.5, uVignette: fx.vignette});
  return out.at[0];
}

// ---- Picking ----
// The scenes mark their objects with own(). Only this extra program reads the marks: it asks map() once
// at the points that were traced anyway. It is made at the first click in a scene, and while it compiles
// the picture stands still, so that the click finds what it was aimed at.
const MOST = 16;                            // objects selected at a time, as in the shader
let picked = [], looking = false, near = null, mask = null, shot = null;      // picked: {kind, n, name}
const kinds = src => new Map([...src.matchAll(/^#define\s+O_(\w+)\s+(\d+)\./gm)].map(m => [+m[2], (m[1][0] + m[1].slice(1).toLowerCase()).replace(/_/g, ' ')]));
const pickSource = src => HEAD + passHead(2) + `#define DIORAMARCH_OWN
vec3 gOwner = vec3(1e9, 0., 0.); vec2 gPart = vec2(0);      // nearest distance, its kind and number; what is being placed
void own(vec3 res, float kind, float n){ if (res.x < gOwner.x && res.y > 0.) gOwner = vec3(res.x, gPart); gPart = vec2(kind, n); }
` + src + `
uniform vec2 uKeys[${MOST}], uSpot; uniform int uCount; uniform vec3 uAt;
void main(){
  outColor = vec4(0); loadClock(); ${src.match(/^vec4 trace\([^{]*\{[^\n]*\n([\s\S]*?)vec3 ro/m)[1]}
  // -2, for the photo mode: four samples of map() around the camera, and the distance at one pixel.
  bool feel = uCount == -2; int i = int(gl_FragCoord.x);
  float t = texelFetch(uTrace, feel ? ivec2(uSpot) : ivec2(gl_FragCoord.xy), 0).x; if (feel && i == 4){ outColor = vec4(t); return; } if (!feel && t <= 0.) return;
  vec3 ro, f, right, up, rd = cameraRay(gl_FragCoord.xy + uJitter, uRes, uCam, ro, f, right, up), at = ro + rd*t;
  if (feel) at = uAt + .003*(i == 0 ? vec3(1, -1, -1) : i == 1 ? vec3(-1, -1, 1) : i == 2 ? vec3(-1, 1, -1) : vec3(1));
  vec3 res = map(at); if (feel){ outColor = vec4(res, 1.); return; }
  own(res, 0., 0.);                         // settles the last one
  if (uCount < 0){ outColor = vec4(gOwner.yz, 0., 1.); return; }
  for (int i = 0; i < uCount; i++) if (distance(uKeys[i], gOwner.yz) < .01) outColor = vec4(1);
}`;
function picker(){
  const s = progs[scene]; if (s.pick?.done) return Promise.resolve(s.pick);
  const p = s.pick ??= program(pickSource(source(scene))), par = gl.getExtension('KHR_parallel_shader_compile');
  return new Promise((done, fail) => { const poll = () => {
    if (gl.isContextLost() || progs[scene] !== s) return fail(Error('The scene changed'));
    if (par && !gl.getProgramParameter(p, par.COMPLETION_STATUS_KHR)) return setTimeout(poll, 30);
    try { finish(p); gl.uniformBlockBinding(p, gl.getUniformBlockIndex(p, 'Clock'), 0); p.done = true; done(p); } catch (e) { fail(e); }
  }; setTimeout(poll, 0); });
}
// count -1 writes kind and number; otherwise the selected objects turn white.
function ask(p, into, count, more = {}){
  gl.bindBufferBase(gl.UNIFORM_BUFFER, 0, clockBuf); gl.useProgram(p); gl.uniform1i(p.u('uCount'), count);
  if (count > 0) gl.uniform2fv(p.u('uKeys'), picked.flatMap(o => [o.kind, o.n]));
  pass(p, into, W, H, {uTrace: traceTex}, {uRes: [W, H], uJitter: shot.jitter, uCam: shot.cam, uAim: shot.aim, uShot: [shot.lens - ownLens(), shot.roll], ...more});
}
function choose(list){
  picked = list; dirty = true; $('picked').hidden = !list.length;
  const names = new Map(); for (const o of list) names.set(o.name, (names.get(o.name) ?? 0) + 1);
  const text = $('pickedText').textContent = [...names].map(([k, c]) => c > 1 ? `${k} × ${c}` : k).join(', ');
  $('exportWhat').textContent = list.length ? `Exports only the selection: ${text}.` : 'Exports the whole scene. Select objects to export only those.';
}
async function pick(x, y, more){
  if (!split || !ready || !shot || looking) return;
  const here = scene; looking = true; let p;
  const slow = setTimeout(() => { $('picked').hidden = false; $('pickedText').textContent = 'Getting ready to select…'; }, 150);
  try { p = await picker(); } catch (e) { if (scene === here && !gl.isContextLost()) console.error(e); }
  clearTimeout(slow); looking = false; if (!p || scene !== here || !ready) return choose(scene === here ? picked : []);
  // Small things are hard to hit: when the pixel itself is ground, take the nearest object close by.
  const box = cv.getBoundingClientRect(), k = W/box.width, cx = Math.floor((x - box.left)*k), cy = Math.floor((box.bottom - y)*k), R = Math.ceil(8*k), side = 2*R + 1, got = new Float32Array(side*side*4);
  gl.activeTexture(gl.TEXTURE0); if (!near) near = {at: target()};
  if (near.w !== W || near.h !== H){ resize(...near.at, W, H, gl.RGBA32F, gl.RGBA, gl.FLOAT, gl.NEAREST); near.w = W; near.h = H; }
  gl.enable(gl.SCISSOR_TEST); gl.scissor(cx - R, cy - R, side, side); ask(p, near.at[1], -1); gl.disable(gl.SCISSOR_TEST);
  gl.readPixels(cx - R, cy - R, side, side, gl.RGBA, gl.FLOAT, got);
  let best = null, least = R*R + 1;
  for (let j = 0; j < side; j++) for (let i = 0; i < side; i++){ const a = (j*side + i)*4, d = (i - R)**2 + (j - R)**2; if (got[a] > 0 && d < least){ least = d; best = {kind: got[a], n: got[a + 1]}; } }
  if (!best) return choose(more ? picked : []);
  best.name = kinds(source(scene)).get(best.kind) ?? 'Object';
  const rest = picked.filter(o => o.kind !== best.kind || Math.abs(o.n - best.n) > .01), known = rest.length < picked.length;
  choose(more ? (known ? rest : [...picked, best].slice(-MOST)) : known && picked.length === 1 ? [] : [best]);
}
function outline(w, h){
  const p = progs[scene].pick; if (!p?.done) return;
  gl.activeTexture(gl.TEXTURE0); if (!mask) mask = {at: target()};
  if (mask.w !== W || mask.h !== H){ resize(...mask.at, W, H, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, gl.LINEAR); mask.w = W; mask.h = H; }
  ask(p, mask.at[1], picked.length);
  gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
  pass(chain.outline, null, w, h, {uMask: mask.at[0]}, {uShift: [shot.jitter[0]/W, shot.jitter[1]/H], uWide: Math.min(devicePixelRatio || 1, 2)*2});
  gl.disable(gl.BLEND);
}
$('pickedClear').onclick = () => choose([]);

// ---- Photo mode ----
// The shaders place the camera at target + distance*direction, and focus at that distance. So a free
// camera needs no maths of its own in them: view() hands over the target that puts it where it stands.
let photo = null, enlarge = 1;              // photo: {pos, yaw, pitch, roll, lens, focus, auto, spot, blur, speed, keys, before}
const ownLens = () => SCENES[scene].lens ?? 2.7, MM = 10.8;      // a lens of 1 here sees what 10.8 mm sees on a full-frame camera
const backward = o => [Math.cos(o.pitch)*Math.sin(o.yaw), Math.sin(o.pitch), Math.cos(o.pitch)*Math.cos(o.yaw)];
function view(){
  if (!photo) return {cam: [S.yaw, S.pitch, reach(S.dist)], aim: [0, 0, 0, 0], lens: ownLens(), roll: 0};
  const b = backward(photo); return {cam: [photo.yaw, photo.pitch, photo.focus], aim: [...photo.pos.map((x, i) => x - photo.focus*b[i]), 1], lens: photo.lens, roll: photo.roll};
}
// Right, up and forward of the camera, tilt included.
function axes(){
  const f = backward(photo).map(x => -x), r0 = [Math.cos(photo.yaw), 0, -Math.sin(photo.yaw)], u0 = [r0[1]*f[2] - r0[2]*f[1], r0[2]*f[0] - r0[0]*f[2], r0[0]*f[1] - r0[1]*f[0]], c = Math.cos(photo.roll), s = Math.sin(photo.roll);
  return [r0.map((x, i) => c*x + s*u0[i]), u0.map((x, i) => c*x - s*r0[i]), f];
}
function enterPhoto(){
  if (photo || !ready || looking || exporting) return;
  const row = new Float32Array(4); gl.bindBuffer(gl.COPY_READ_BUFFER, clockBuf); gl.getBufferSubData(gl.COPY_READ_BUFFER, TARGET*16, row); gl.bindBuffer(gl.COPY_READ_BUFFER, null);
  const [yaw, pitch, dist] = view().cam, b = backward({yaw, pitch});
  photo = {pos: b.map((x, i) => row[i] + dist*x), yaw, pitch, roll: 0, lens: ownLens(), focus: dist, auto: true, spot: null, blur: S.fx.dof, speed: [0, 0, 0], keys: new Set(), pan: false, busy: false, before: {play: S.play, look: S.look}};
  photo.safe = [...photo.pos]; photo.table = +(source(scene).match(/const float TABLE_Y\s*=\s*(-?[\d.]+)/)?.[1] ?? -.78); S.play = false; dirty = true;
  document.querySelector('.app-shell').classList.add('taking-photos'); $('photo').hidden = false; $('photoNote').textContent = ''; $('photoLook').value = S.look; cv.focus({preventScroll: true}); syncPhoto(); syncPlaybackButton();
  // Name the keys as this keyboard does: the W key is a Z in France.
  const french = /^fr(?!-CA|-CH)/.test(navigator.language) ? {KeyW: 'z', KeyA: 'q', KeyQ: 'a'} : {}, label = map => { for (const k of document.querySelectorAll('#photo kbd[data-code]')) k.textContent = (map?.get(k.dataset.code) ?? french[k.dataset.code] ?? k.dataset.code.slice(3)).toUpperCase(); };
  label(); navigator.keyboard?.getLayoutMap?.().then(label, () => {});
  if (split) picker().catch(e => { if (!gl.isContextLost() && photo) console.error(e); });
}
function leavePhoto(){
  if (!photo) return;
  S.play = photo.before.play; S.look = photo.before.look; photo = null; dirty = true;
  document.querySelector('.app-shell').classList.remove('taking-photos', 'bare-photo'); $('photo').hidden = true; syncPlaybackButton(); $('photoOpen').focus({preventScroll: true});
}
const clampTo = (x, a, b) => Math.min(b, Math.max(a, x));
function setLens(x){ photo.lens = clampTo(x, 14/MM, 200/MM); dirty = true; syncPhoto(); }
function setFocus(x){ photo.auto = false; photo.spot = null; photo.focus = clampTo(x, .05, 12); dirty = true; syncPhoto(); }
function setTilt(x){ photo.roll = clampTo(x, -Math.PI/4, Math.PI/4); dirty = true; syncPhoto(); }
function syncPhoto(){
  const set = (id, x, text) => { if (document.activeElement !== $(id) || !$(id).matches(':active')) $(id).value = x; $(id + 'Value').textContent = text; };
  set('photoLens', Math.log(photo.lens*MM), `${Math.round(photo.lens*MM)} mm`); set('photoFocus', Math.log(photo.focus), `${photo.focus < 1 ? photo.focus.toFixed(2) : photo.focus.toFixed(1)} m`);
  set('photoBlur', photo.blur*100, `${Math.round(photo.blur*100)}%`); set('photoTilt', photo.roll*180/Math.PI, `${Math.round(photo.roll*180/Math.PI)}°`);
  $('photoAuto').setAttribute('aria-pressed', photo.auto && !photo.spot); $('photoPlay').textContent = S.play ? 'Freeze time' : 'Run time';
}
// Radians for one pixel of the page, so that the scene stays under the pointer.
const perPixel = () => 2/(.9*Math.min(cv.clientWidth, cv.clientHeight)*photo.lens);
function turn(dx, dy){
  const c = Math.cos(photo.roll), s = Math.sin(photo.roll);
  photo.yaw += c*dx - s*dy; photo.pitch = clampTo(photo.pitch - (s*dx + c*dy), -1.5, 1.5); dirty = true;
}
function shift(x, y, z){ const [r, u, f] = axes(); photo.pos = photo.pos.map((p, i) => p + r[i]*x + u[i]*y + f[i]*z); dirty = true; }
function movePhoto(e, p){
  if (photo.busy) return;
  const dx = e.clientX - p[0], dy = e.clientY - p[1], k = perPixel();
  if (pts.size === 1 && !photo.pan) return turn(dx*k, dy*k);
  const by = clampTo(photo.focus, .3, 8)*k/pts.size; if (canMove()) shift(-dx*by, dy*by, 0);
  if (pts.size > 1 && canMove()){ const o = [...pts].find(([id]) => id !== e.pointerId)[1], was = Math.hypot(p[0]-o[0], p[1]-o[1]), now = Math.hypot(e.clientX-o[0], e.clientY-o[1]); if (was > 5 && now > 5) shift(0, 0, Math.log(now/was)*clampTo(photo.focus, .3, 8)*.6); }
}
// A click sets the focus on what is there. Auto keeps it on the middle of the picture.
function focusAt(x, y){ const b = cv.getBoundingClientRect(); photo.spot = [clampTo((x - b.left)/b.width, 0, .999), clampTo((b.bottom - y)/b.height, 0, .999)]; photo.auto = false; dirty = true; }
// Physical keys, so that they sit in the same place on every keyboard.
const MOVES = {KeyW:[0,0,1], KeyS:[0,0,-1], KeyA:[-1,0,0], KeyD:[1,0,0], KeyE:[0,1,0], KeyQ:[0,-1,0]};
function photoKey(e){
  if (e.ctrlKey || e.metaKey || e.target.matches?.('select')) return;
  const slider = e.target.matches?.('input'), button = e.target.matches?.('button'), arrow = {ArrowLeft:[.05,0], ArrowRight:[-.05,0], ArrowUp:[0,.05], ArrowDown:[0,-.05]}[e.key];
  if (e.code in MOVES) photo.keys.add(e.code);
  else if (e.key === 'Shift' || e.key === 'Alt') photo.keys.add(e.key);
  else if (e.key === 'Escape' || e.key === 'p') leavePhoto();
  else if (arrow && !slider) { if (!photo.busy) turn(arrow[0]*2.7/photo.lens, arrow[1]*2.7/photo.lens); }
  else if (e.key === ' ' && !button) $('photoPlay').click();
  else if (e.key === 'Enter' && !button) takePhoto();
  else return;
  e.preventDefault();
}
addEventListener('keyup', e => { if (photo) photo.keys.delete(e.code in MOVES ? e.code : e.key); });
addEventListener('blur', () => photo?.keys.clear());
const canMove = () => !split || !!progs[scene]?.pick?.done;        // until then nothing would stop it at the walls
const GAP = .03;                            // the camera keeps this far from things
function photoStep(dt){
  const {keys, speed} = photo, [r, , f] = axes(), pace = (SCENES[scene].inside ? .6 : 1.3)*(keys.has('Shift') || pad.fast ? 3 : 1)*(keys.has('Alt') ? .2 : 1), wish = [0, 0, 0], ease = 1 - Math.exp(-dt/90);
  for (const [x, y, z] of [...Object.keys(MOVES).filter(k => keys.has(k)).map(k => MOVES[k]), pad.move]) for (let i = 0; i < 3; i++) wish[i] += r[i]*x + f[i]*z + (i === 1 ? y : 0);
  const size = Math.max(1, Math.hypot(...wish)); for (let i = 0; i < 3; i++) speed[i] += (wish[i]/size*pace - speed[i])*ease;
  if (Math.hypot(...speed) < .004) speed.fill(0); else if (canMove()){ photo.pos = photo.pos.map((x, i) => x + speed[i]*dt/1000); dirty = true; }
  const flat = Math.hypot(photo.pos[0], photo.pos[2]), most = 14; if (flat > most){ photo.pos[0] *= most/flat; photo.pos[2] *= most/flat; }
  photo.pos[1] = clampTo(photo.pos[1], photo.table + .06, 10);
  if (dirty || rest < 4) feel(dt);
}
// Asks the scene how far the nearest thing is, steps back from it, and measures the focus.
function feel(dt){
  const p = progs[scene]?.pick; if (!split || !p?.done || !shot || !W) return;
  gl.activeTexture(gl.TEXTURE0); if (!near) near = {at: target()};
  if (near.w !== W || near.h !== H){ resize(...near.at, W, H, gl.RGBA32F, gl.RGBA, gl.FLOAT, gl.NEAREST); near.w = W; near.h = H; }
  const at = photo.spot ?? [.5, .5], got = new Float32Array(20);
  gl.enable(gl.SCISSOR_TEST); gl.scissor(0, 0, 5, 1); ask(p, near.at[1], -2, {uAt: photo.pos, uSpot: [Math.floor(at[0]*W), Math.floor(at[1]*H)]}); gl.disable(gl.SCISSOR_TEST);
  gl.readPixels(0, 0, 5, 1, gl.RGBA, gl.FLOAT, got);
  const d = [0, 4, 8, 12].map(i => got[i]), solid = [1, 5, 9, 13].some(i => got[i] > 0);       // material 0 is only a bounding shape
  const g = [d[0] - d[1] - d[2] + d[3], -d[0] - d[1] + d[2] + d[3], -d[0] + d[1] - d[2] + d[3]].map(x => x/.012), slope = Math.hypot(...g), gap = (d[0] + d[1] + d[2] + d[3])/4/Math.max(slope, .25);
  if (!solid || gap >= GAP*.98) photo.safe = [...photo.pos];
  else { if (slope > .1 && gap > -.3) photo.pos = photo.pos.map((x, i) => x + g[i]/slope*(GAP - gap)); else photo.pos = [...photo.safe]; dirty = true; }
  if (!photo.auto && !photo.spot) return;
  let t = got[16];
  if (!(t > 0)){                            // the table is not part of the trace
    const [r, u, f] = axes(), side = .9*Math.min(W, H), x = (2*at[0] - 1)*W/side, y = (2*at[1] - 1)*H/side, v = f.map((k, i) => k*photo.lens + r[i]*x + u[i]*y), down = v[1]/Math.hypot(...v); t = down < -.001 ? (photo.table - photo.pos[1])/down : 12;
  }
  t = clampTo(t, .05, 12); const next = photo.spot || Math.abs(t - photo.focus) < .01*t ? t : photo.focus + (t - photo.focus)*(1 - Math.exp(-dt/120));
  if (Math.abs(next - photo.focus) > .002*photo.focus){ photo.focus = next; dirty = true; }
  photo.spot = null; syncPhoto();
}
// The picture on the page, drawn larger and averaged over many frames, saved without the controls.
async function takePhoto(){
  if (!photo || photo.busy || !ready) return;
  const mine = photo, play = S.play, note = $('photoNote'), here = scene; mine.busy = true; mine.keys.clear(); mine.speed.fill(0); S.play = false; $('photoTake').disabled = true; note.textContent = 'Taking the photo…';
  try {
    const wait = () => new Promise(r => setTimeout(r, 0)), px = new Uint8Array(4), flush = () => gl.readPixels(0, 0, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, px);
    seen = 0; draw(1, false, true); gl.bindFramebuffer(gl.FRAMEBUFFER, null); flush(); let from = performance.now(); draw(1, false, true); gl.bindFramebuffer(gl.FRAMEBUFFER, null); flush();
    const ms = performance.now() - from, wish = +$('photoSize').value;
    enlarge = Math.max(1, Math.min(wish, Math.sqrt(400/ms), Math.sqrt(14e6/(cv.width*cv.height))));      // no frame may keep the GPU so long that it is reset
    const frames = temporal() ? 32 : 1; seen = 0;
    for (let i = 1; i < frames; i++){ draw(1, false, true); gl.bindFramebuffer(gl.FRAMEBUFFER, null); flush(); await wait(); if (photo !== mine || scene !== here || !ready) return; }
    draw(1, false, true); const w = cv.width, h = cv.height, blob = await new Promise(r => cv.toBlob(r, 'image/png')); if (!blob) throw Error('The browser did not return a picture');
    const a = document.createElement('a'), url = URL.createObjectURL(blob); a.href = url; a.download = `${momentName()}-photo.png`; a.click(); setTimeout(() => URL.revokeObjectURL(url), 6e4);
    note.textContent = `Saved ${w} × ${h}.` + (enlarge < wish*.98 ? ' Smaller than asked, to spare the GPU.' : '');
  } catch (e) { console.error(e); note.textContent = `The photo failed. ${e.message}`; }
  finally { enlarge = 1; seen = 0; dirty = true; mine.busy = false; $('photoTake').disabled = false; if (photo === mine) { S.play = play; syncPhoto(); } }
}
$('photoOpen').onclick = enterPhoto; $('photoExit').onclick = leavePhoto; $('photoTake').onclick = takePhoto;
$('photoLens').oninput = e => setLens(Math.exp(e.target.value)/MM);
$('photoFocus').oninput = e => setFocus(Math.exp(e.target.value));
$('photoBlur').oninput = e => { photo.blur = e.target.value/100; dirty = true; syncPhoto(); };
$('photoTilt').oninput = e => setTilt(e.target.value*Math.PI/180);
$('photoAuto').onclick = () => { photo.auto = !photo.auto; photo.spot = null; dirty = true; syncPhoto(); };
$('photoPlay').onclick = () => { if (photo.busy) return; if (!S.play && S.timeline >= duration()){ S.timeline = 0; applyTimeline(); } S.play = !S.play; dirty = true; syncPhoto(); };
$('photoLook').onchange = e => { S.look = e.target.value; dirty = true; cv.focus({preventScroll: true}); };

// ---- Gamepad ----
// Read once per frame. Only the standard layout is used: with any other, a resting trigger could look like a pushed stick.
// Buttons by place: 0-3 bottom, right, left, top; 4-7 shoulders and triggers; 8 View, 9 Menu; 10, 11 stick presses; 12-15 D-pad.
const pad = {move: [0, 0, 0], fast: false, was: new Map(), at: null, seen: 0, help: 0, id: null};      // at: the pointer, 0..1 across the page
const PAD_NAMES = {
  xbox: ['A', 'B', 'X', 'Y', 'LB', 'RB', 'LT', 'RT', 'View', 'Menu', 'left stick press', 'right stick press'],
  sony: ['✕', '○', '□', '△', 'L1', 'R1', 'L2', 'R2', 'Create', 'Options', 'L3', 'R3'],
  nintendo: ['B', 'A', 'Y', 'X', 'L', 'R', 'ZL', 'ZR', '−', '+', 'left stick press', 'right stick press'],
};
const shell = document.querySelector('.app-shell');
function padHelp(ms){ pad.help = ms; $('padHelp').hidden = !ms; }
function namePad(id){
  if (pad.id === id) return;
  pad.id = id; labelPad();
}
function labelPad(){
  const id = pad.id ?? '', names = PAD_NAMES[/054c|playstation|dualshock|dualsense/i.test(id) ? 'sony' : /057e|nintendo|joy-con|switch pro/i.test(id) ? 'nintendo' : 'xbox'];
  for (const k of document.querySelectorAll('kbd[data-pad]')) k.textContent = names[k.dataset.pad];
}
addEventListener('padlabels', labelPad);      // the About popup is only in the page while open
// A stick at rest is never exactly at zero, and small pushes should move slowly.
function stick(p, i){
  const x = p.axes[i] || 0, y = p.axes[i + 1] || 0, size = Math.hypot(x, y), k = size < .15 ? 0 : Math.min(1, (size - .15)/.8)**2/size;
  return [x*k, y*k];
}
function movePointer(x, y, dt){
  if (!pad.at) pad.at = [.5, .5];
  const w = cv.clientWidth, h = cv.clientHeight, k = Math.min(w, h)*.9*dt/1000, floor = clampTo(($('panel').getBoundingClientRect().top - cv.getBoundingClientRect().top)/h, .2, 1);      // the controls cover the rest
  pad.at = [clampTo(pad.at[0] + x*k/w, 0, .999), clampTo(pad.at[1] + y*k/h, 0, floor - .001)];
  Object.assign($('padPointer').style, {left: `${pad.at[0]*100}%`, top: `${pad.at[1]*100}%`}); $('padPointer').hidden = false; pad.seen = 3000;
}
function hidePointer(){ pad.seen = 0; $('padPointer').hidden = true; }
const nextOf = (list, now, by) => list[(list.indexOf(now) + by + list.length) % list.length];
function padStep(dt){
  pad.move = [0, 0, 0]; pad.fast = false;
  if (pad.seen && (pad.seen -= dt) <= 0) hidePointer();
  if (pad.help && Number.isFinite(pad.help) && (pad.help -= dt) <= 0) padHelp(0);
  const all = [...(navigator.getGamepads?.() ?? [])].filter(p => p?.connected && p.mapping === 'standard'); if (!all.length) return;
  let active = null;
  for (const p of all){
    const on = p.buttons.map(b => b.pressed || b.value > .5), was = pad.was.get(p.index) ?? on; pad.was.set(p.index, on);      // the press that wakes a gamepad does nothing else
    if (!active && (on.some(Boolean) || p.buttons.some(b => b.value > .05) || was.some(Boolean) || stick(p, 0).some(Boolean) || stick(p, 2).some(Boolean))) active = {p, on, hit: i => on[i] && !was[i]};
  }
  if (!active || !document.hasFocus()) return;      // the gamepad may be playing something else
  const {p, on, hit} = active, [lx, ly] = stick(p, 0), [rx, ry] = stick(p, 2), pull = i => { const v = p.buttons[i]?.value ?? 0; return v < .05 ? 0 : v; }, s = dt/1000;
  namePad(p.id); shell.classList.add('using-pad');
  if (photo){
    if (hit(1)) return leavePhoto();
    if (photo.busy) return;
    pad.move = [lx, pull(7) - pull(6), -ly]; pad.fast = !!on[10];
    if (rx || ry) turn(-rx*5.4/photo.lens*s, -ry*5.4/photo.lens*s);
    const zoomed = on[12] - on[13], focused = on[15] - on[14], tilted = on[5] - on[4];
    if (zoomed) setLens(photo.lens*Math.exp(zoomed*s));
    if (focused) setFocus(photo.focus*Math.exp(focused*s));
    if (tilted) setTilt(photo.roll + tilted*s*.5);
    if (hit(11)) setTilt(0);
    if (hit(2)) $('photoAuto').click();
    if (hit(3)){ S.look = $('photoLook').value = nextOf(Object.keys(LOOKS), S.look, 1); dirty = true; }
    if (hit(8)) shell.classList.toggle('bare-photo');
    if (hit(9)) $('photoPlay').click();
    if (hit(0)){ shell.classList.remove('bare-photo'); takePhoto(); }
    return;
  }
  if (rx || ry) look(-rx*1.9*s, -ry*1.5*s);
  if (pull(7) || pull(6)) zoom(Math.exp((pull(6) - pull(7))*1.2*s));
  if (lx || ly) movePointer(lx, ly, dt);
  if (on[4] !== on[5]){ untold = false; S.timeline += (on[5] - on[4])*s*duration()/14; applyTimeline(); dirty = true; }
  if (hit(0) || hit(2)){ movePointer(0, 0, 0); const b = cv.getBoundingClientRect(); pick(b.left + pad.at[0]*b.width, b.top + pad.at[1]*b.height, hit(2)); }
  if (hit(1)){ choose([]); hidePointer(); }
  if (hit(8)) padHelp(pad.help ? 0 : Infinity);
  if (hit(9)) $('play').click();
  if (hit(11) && SCENES[scene].ages) $('follow').click();
  if (hit(12) || hit(13)){ S.look = nextOf(Object.keys(LOOKS), S.look, hit(12) ? 1 : -1); dirty = true; }
  if (hit(14) || hit(15)) location.hash = nextOf(Object.keys(SCENES), scene, hit(15) ? 1 : -1);
  if (hit(3)) enterPhoto();
}
addEventListener('gamepadconnected', e => {
  if (e.gamepad.mapping !== 'standard') return console.warn(`Gamepad ignored, its layout is unknown to this browser: ${e.gamepad.id}`);
  namePad(e.gamepad.id); shell.classList.add('using-pad'); if (!photo && !pad.help) padHelp(9000);
});
addEventListener('gamepaddisconnected', e => { pad.was.delete(e.gamepad.index); shell.classList.remove('using-pad', 'bare-photo'); padHelp(0); hidePointer(); });
// Back to the mouse or the keyboard: show their help, and the controls if they were hidden.
const padDown = e => { if (e.type === 'pointermove' && !e.movementX && !e.movementY) return; shell.classList.remove('using-pad', 'bare-photo'); if (pad.seen) hidePointer(); };
for (const type of ['pointermove', 'pointerdown', 'keydown']) addEventListener(type, padDown, {passive: true});

// ---- Export ----
// Saves the moment on the timeline as an FBX mesh. The time is frozen at the click: playback
// pauses, and moving the timeline or changing the scene meanwhile does not touch the file.
let exporting = null, lastExport = null;
// Thinnest part each kind of printer can make, in millimetres. Anything thinner is thickened to it.
const PRINTERS = {resin: {thin: .3, format: 'stl'}, filament: {thin: .8, format: 'stl'}, colour: {thin: .8, format: 'fbx'}};
// print: {width, thin} in millimetres and format 'stl' or 'fbx'. Then the file is one closed solid in real size.
// Scene, date and hour, for file names.
function momentName(){
  const {name, ages} = SCENES[scene], x = wrap(S.age), d = new Date(START + Math.min(364, Math.floor(x*365))*864e5);
  const when = ages ? ages[Math.min(Math.floor(S.age), ages.length - 1)].name.replace(/^The /, '') : `${d.getUTCDate()}-${d.toLocaleString('en', {month:'short', timeZone:'UTC'})}`;
  const minutes = Math.floor(S.day*1440), hour = `${String(Math.floor(minutes/60)).padStart(2, '0')}h${String(minutes % 60).padStart(2, '0')}`;
  return `dioramarch-${name}-${when}-${hour}`.toLowerCase().replace(/[^a-z0-9]+/g, '-');
}
async function makeFbx(detail, print = null){
  const k = scene, {name} = SCENES[k], file = momentName();
  const moment = [S.t, S.age, S.day], cam = [S.yaw, S.pitch, reach(S.dist)], clock = prog.clock, mine = exporting;
  // With a selection only those objects are exported, each complete, also where the ground hides it.
  const only = picked.map(({kind, n}) => [kind, n]), what = [...new Set(picked.map(o => o.name))], part = what.slice(0, 3).join('-').toLowerCase().replace(/[^a-z0-9]+/g, '-');
  const result = await (print ? printScene : exportScene)({...print, inside: !!SCENES[k].inside, gl, source: source(k), only, title: only.length ? what.join(', ') : name, file: file + (part && `-${part}`), rows: ROWS, cells: DETAILS[detail] ?? 0,
    clock: into => { gl.useProgram(clock); gl.uniform3fv(clock.u('uClock'), moment); gl.uniform3fv(clock.u('uCam'), cam); captureClock(into); },
    progress: (text, done) => { if (mine){ $('exportText').textContent = text; $('exportBar').value = done; } }, cancelled: () => !!mine?.stop});
  lastExport = result.stats;
  return {...result, file: file + (part && `-${part}`) + (print ? `-print-${print.width}mm.${print.format}` : '.fbx')};
}
async function startExport(detail){
  if (exporting || !ready) return;
  exporting = {stop: false}; const resume = S.play, note = $('exportNote');
  S.play = false; dirty = true; note.textContent = ''; $('exportStatus').hidden = false; $('exportWork').hidden = false; $('exportCancel').textContent = 'Cancel';
  for (const b of document.querySelectorAll('[data-export]')) b.disabled = true;
  try {
    const r = await makeFbx(detail, PRINTERS[detail] && {...PRINTERS[detail], width: +$('printWidth').value}), a = document.createElement('a'), url = URL.createObjectURL(r.blob);
    a.href = url; a.download = r.file; a.click(); setTimeout(() => URL.revokeObjectURL(url), 6e4);
    note.textContent = `Saved ${r.file}: ${r.faces.toLocaleString('en')} faces, ${(r.blob.size/1e6).toFixed(1)} MB.` + (r.size ? ` ${r.size.map(x => Math.round(x)).join(' × ')} mm.` + (r.loose ? ` Left out ${r.loose} floating part${r.loose > 1 ? 's' : ''} that nothing holds up.` : '') + (r.stats.flaws ? ` ${r.stats.flaws} edges are not closed: let the slicer repair the file.` : '') : '');
  } catch (e) {
    if (!(e instanceof Cancelled)) console.error(e);
    note.textContent = e instanceof Cancelled ? '' : `The export failed. ${e.message}`;
  }
  $('exportWork').hidden = true; $('exportStatus').hidden = !note.textContent; $('exportCancel').textContent = 'Close';
  for (const b of document.querySelectorAll('[data-export]')) b.disabled = false;
  exporting = null; if (resume && !S.play){ S.play = true; dirty = true; } syncPlaybackButton();
}
for (const b of document.querySelectorAll('[data-export]')) b.onclick = () => startExport(b.dataset.export);
$('exportCancel').onclick = () => { if (exporting) exporting.stop = true; else $('exportStatus').hidden = true; };

// ---- Sound ----
// Written in sound.ts. Nothing exists until the button is pressed.
let ears = null;
const moment = () => ({scene, t: S.t, age: S.age, day: S.day, unit: yearSeconds(), night: night(), wet: raining()});
const hear = (e = ears, run = ready && S.play && !document.hidden && !photo?.busy) => e?.tick(moment(), run, S.speed, S.fx.on && S.fx.sky ? events()[0] : 0);
// The story scenes are also read aloud. A caption is known by scene, age and beat: saga-3-1.
const captions = () => (SCENES[scene].ages || []).flatMap((a, i) => a.beats.map((b, k) => [`${scene}-${i}-${k}`, b[1]]));
let toldAt = 0;
function tell(){
  if (!ears?.voice) return;
  const ages = SCENES[scene].ages, i = ages && Math.min(Math.floor(S.age), ages.length - 1), run = ready && S.play && !document.hidden && !photo && drag !== 'timeline', jumped = Math.abs(S.t - toldAt) > 1.5*Math.max(1, S.speed); toldAt = S.t;
  ears.voice.tick(ages ? `${scene}-${i}-${ages[i].beats.indexOf(beat())}` : '', run, jumped);
}
setInterval(() => { hear(); tell(); }, 100);
// Plays the next seconds into a buffer instead of the speakers, for tools/check.mjs.
async function listen(seconds){
  const was = {...S}, held = frame.hold, ac = new OfflineAudioContext(2, 22050*seconds, 22050), e = openSound(ac); S.speed = 1; frame.hold = true;      // no pictures meanwhile
  for (let i = 0; i < seconds*10; i++) ac.suspend(i/10).then(() => { hear(e, true); step(.1); ac.resume(); });
  const b = await ac.startRendering(); Object.assign(S, was); frame.hold = held; dirty = true; return b;
}
// The browser allows no sound before a click, and by then a story is under way. So the first time the sound comes on
// during the first chapter, the story begins again and no line is missed. Not if the timeline was moved by hand.
const tellFromStart = () => {
  if (untold && SCENES[scene].ages && timelineScene === scene && S.timeline < 1){ S.timeline = 0; applyTimeline(); dirty = true; }
  untold = false;
};
const syncSoundButton = () => {
  const active = !!ears, label = active ? 'Mute sound' : 'Enable sound';
  $('sound').setAttribute('aria-pressed', active); $('sound').setAttribute('aria-label', label); $('sound').title = label;
  $('soundIcon').firstElementChild.setAttribute('d', active
    ? 'M11 5 6 9H3v6h3l5 4zM15.5 8.5a5 5 0 0 1 0 7M18.5 5.5a9 9 0 0 1 0 13'
    : 'M11 5 6 9H3v6h3l5 4zM17 9l5 6m0-6-5 6');
};
syncSoundButton();
$('sound').onclick = () => { if (ears){ ears.ac.close(); ears = null; } else { ears = openSound(new AudioContext()); ears.voice = openNarrator(ears.ac, ears.duck); tellFromStart(); } syncSoundButton(); hear(); };

let last = 0, statAt = 0, rest = 0, stillScale = 1;
function frame(now){
  requestAnimationFrame(frame);
  const dt = Math.min(100, now - last); last = now;
  if (!ready) return;                       // while a scene loads, the last one stands still
  if (!frame.hold) padStep(dt);
  if (S.play && !frame.hold && !looking && !photo?.busy) step(dt/1000*S.speed);
  if (!frame.hold && !photo) follow(matchMedia('(prefers-reduced-motion: reduce)').matches ? 1e6 : dt);
  if (frame.hold || looking || photo?.busy) return;
  if (photo) photoStep(dt);
  // Once nothing moves, keep averaging for a moment, at full size if the GPU can take it.
  // After that a paused scene costs nothing.
  const still = !dirty;
  if (still && (!temporal() || seen >= STILL)) return;
  if (!still){ if (rest > 5) settle = ema = 0; rest = 0; }
  else if (++rest === 1) seen = Math.min(seen, 4);
  else if (rest === 5) stillScale = S.quality === '0' && gpuMs && gpuMs/(scale*scale) < 60 ? 1 : scale;
  dirty = false;
  if (tq) pollTimer();
  if (S.play || photo && !still) adapt(dt); else if (S.quality !== '0') scale = +S.quality;
  draw(rest > 5 ? stillScale : scale, false, still); ui();
  if (now - statAt > 400){ statAt = now; $('stat').textContent = `${W} × ${H}\n` + (gpuMs ? `${gpuMs.toFixed(1)} ms GPU` : S.play ? `${(1000/Math.max(dt, 1)).toFixed(0)} fps` : 'Paused'); }
}
const ro = new ResizeObserver(() => dirty = true); ro.observe(cv);

function start(saved){
  if (ears) ears.ac.close();
  ears = null; syncSoundButton();
  Object.assign(S, saved?.S || {});
  $('speed').value = S.speed;
  scene = fromHash(); Object.assign(S, opening()); untold = true; chapters(); ui();
  if (!gl) { $('msg').textContent = 'This page needs WebGL2, which this browser or device does not offer.'; return; }
  cv.addEventListener('webglcontextlost', e => { e.preventDefault(); ready = false; leavePhoto(); $('msg').textContent = 'The GPU reset. Restoring the scene.'; });
  cv.addEventListener('webglcontextrestored', init);
  init(); requestAnimationFrame(frame);
}
// Used by tools/*.mjs, and handy in the console: dioramarch.S.age = 2.9
// still(n) draws the picture a paused page settles on, from n frames.
window.dioramarch = {LOOKS, FX, events, ears: () => ears, listen, captions, seen: () => seen, still: (n = 1) => { seen = 0; for (let i = 0; i < n; i++) draw(1, false, true); }, source: k => source(k), passSource, VS, HEAD,
  follow, use: src => { const p = sceneProgram(src); finishScene(p); if (prog && !Object.values(progs).includes(prog)) each(prog, q => gl.deleteProgram(q)); prog = p; },   // swap in an edited scene
  pick, photo: () => photo, takePhoto, picked: () => picked, makeFbx, lastExport: () => lastExport, S, gl, draw, ui, isReady: () => ready, error: () => $('msg').textContent, hold: v => frame.hold = v, touch: () => dirty = true, size: () => [W, H], hits: () => split && traceTex, bind: () => gl.bindFramebuffer(gl.FRAMEBUFFER, split ? bufs.picture.at[1] : fbo)};
const hot = window.claude?.hot;
hot?.snapshot?.(() => ({S}));
hot?.ready ? hot.ready(start) : start(hot?.data);
}
