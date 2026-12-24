# Leaping Tiger

A 3D multiplayer party brawler for a friend group: animal fighters knock each other out of an arena with charged, golf-style hits. The flavour is kung fu animals, the rules come from sumo and the attacks feel like battle golf.

## Language

**Fighter**:
An animal character that a player controls in a match.
_Avoid_: Character, hero, avatar, player (a player is the person; the fighter is what they control)

**Archetype**:
A fighter's weight class (Heavy, Medium or Light), which sets how heavy they are, how fast they move and swing, and how far their club reaches. Each animal belongs to one archetype.
_Avoid_: Class, type, tier

**Trait**:
The one small rule that sets an animal apart from the others in its archetype, such as a wider swing arc or a longer dodge. It changes one or two numbers, never adds a new move.
_Avoid_: Perk, ability, passive, special

**Signature**:
Each animal's own special move, on its own button with a cooldown, such as Rhino's Iron Wall Charge or Frog's Ping-Pong Smash. Unlike a trait it is a whole new move. A parry catches a signature's strike just like a swing. Every Signature starts with a brief moment in which the fighter cannot be touched (strikes, Shockwaves and hazards pass through it, as through a Dodge), and most then have Armor until their last strike; what is left of the move after that is open.
_Avoid_: Special, ultimate, super, ability, skill

**Armor**:
What a Signature has after its untouchable start-up, until its last strike lands (a dash, a bounce chain, a cast, Pouch Punch's bound but not its flurry; not a burrow, a Hair Clone, an Umbrella Glide or a Lotus Dance, which are untouchable or rooted already): a strike still lands and drains some Balance, but it neither knocks the fighter back nor stops the move, and a Shockwave or a hazard cannot launch it. A strike on a fighter already at zero Balance is still a Smash and launches it, and a Parry (or a Lotus Dance) still turns the Signature's strike back and ends it.
_Avoid_: Super armor, hyper armor, poise, invincibility (the start-up is "untouchable")

**Hair Clone**:
The Monkey's Signature: like the Monkey King plucking a hair and blowing it into a double, it vanishes for a moment and leaves a decoy of itself where it stood. While vanished it cannot be touched and its opponents cannot see it; the decoy can be struck, and a strike pops it in a puff of smoke without hurting the Monkey. When the Monkey reappears (its time runs out, or its player presses the Signature again), a decoy still standing spins once, striking all round like a spin, and vanishes. The Monkey is not there to take a turn-back, so a Parry cannot turn the spin back (nor can a Lotus Dance); a Dodge still avoids it. Its player can also reappear by Swing: the Monkey stands in sight for a blink, winding up (time to Parry on a quick reaction), then its staff shoots out to full length in a long, narrow line along its aim, a Signature strike that a Parry turns back like any other. The decoy, if still standing, pokes from its spot toward where its player aimed (the mouse) instead of spinning; a Parry stops that poke but turns nothing back.
_Avoid_: Shadow clone, illusion, invisibility (the move); in code the decoy is a "clone"

**Power Chord**:
The Rabbit's Signature: she burrows, untouchable, moving underground, then pops up striking and slams a chord on her guitar. Three sound pulses ring out from where she popped up, each one reaching further and pushing harder. The pulses are Shockwaves, not strikes; a strike on her cuts the chord short, and a parried pop-up plays no chord.
_Avoid_: Sonic boom, burrow (the whole move)

**Cheese Puddle**:
What the Mouse's Signature, Cheesy Scurry, leaves where it started: a puddle that lasts a few seconds and slows any opponent who steps in it for a moment after. It never slows the Mouse or his teammates, nor a fighter dodging, in the air or untouchable. It is not a strike.
_Avoid_: Trap, slow field; in code "cheese"

**Ping-Pong Smash**:
The Frog's Signature: his tongue pulls the first fighter in a lane in, and as they arrive his paddle smacks them back out along the pull line. The smack is a Signature strike, so a Parry turns it back on the Frog, and it never hits a teammate.
_Avoid_: Tongue Lash (the old move), grab

**Umbrella Glide**:
The Duck's Signature: she opens her umbrella and glides, falling slowly and steering, for up to about two seconds or until her player presses again to drop. Nothing can hit her while the umbrella is open. It works mid-Knockback, even after she has been knocked off past the edge (unless it was a Smash), and can be opened up to ten metres below the rim to float her back. She lands with a scolding umbrella whack, a strike all round the landing point that a Parry turns back.
_Avoid_: Flap (the old move), float

**Secret Fighter**:
A Fighter every build has but no fighter select shows until its player unlocks it for that run of the game (nothing is saved): Princess Sparkle, the unicorn, unlocked by typing `eternalflame` or the d-pad's Up Up Down Down Left Right Left Right. Bots never pick one and Training's dummy is never one, but a Room accepts one from any player, and every player sees it in a match.
_Avoid_: Hidden character, unlockable, DLC

**Horn Beam**:
Princess Sparkle's Signature: she rears up (a short Telegraph, with Armor after the untouchable start-up), then a rainbow beam fires from her horn along her aim for about a second, pushing everyone in it steadily away from her, a pulse at a time; she can steer it a little. Each pulse is a Signature strike: a Parry turns it back and ends the beam, a Dodge lets it pass, Armor takes only its drain, it never touches a teammate, and on a fighter at zero Balance it is a Smash. The beam itself has no Armor: a strike on her ends it. Her Club is her horn: she holds none, and her Swings are horn thrusts and head-tosses.
_Avoid_: Laser, rainbow blast

**Bounce Bounce Pounce**:
The Tiger's Signature: three chained bounces, steered with the aim as it flies, like a boastful Tigger. Each landing strikes every fighter around it, the third (the pounce) the hardest and with the Tiger's Shockwave. Through its first two bounces it has Armor, so a strike then only costs Balance (a Smash still launches); struck in the last, big hop, or Parried, it stops; a landing off the Arena is a Ring-out.
_Avoid_: Pounce (the move it replaced), jump, hop (as the move's name)

**Lotus Dance**:
The Crane's Signature: a spinning dance on one leg, in which nothing can move the Crane (no knockback, no hazard launch, no sumo shove; a Shockwave only costs it Balance) and every strike that reaches it, a Signature's or a Flash Cut's too, is turned back like a Parry for the whole dance: the striker is spun round and flung, and the Crane loses nothing. A teammate's strike just passes, as always.
_Avoid_: Rooted Stance (the move it replaced), counter, stance

**Pouch Punch**:
The Kangaroo's Signature: big boxing gloves pop out of its pouch, it crouches and bounds about 4 m along its aim with Armor (it cannot be steered, and a strike in mid-air drains its Balance but does not stop it), then lands into a flurry of three quick jabs as it steps in (each barely moves anyone, so the next one still lands; the flurry has no Armor) and rocks back on its tail for a double kick that launches, with the Kangaroo's Shockwave. A Parry on any blow turns it back and ends the flurry.
_Avoid_: Tail Kick (the move it replaced), combo

**Shockwave**:
The weaker area shove a Signature gives the fighters around it on top of its own strike, such as Rhino's tremor or Elephant's gust: a little balance lost and a modest knockback that fades with distance. It is not a strike, so a Parry does not turn it back, but a fighter in its parry window, dodging or in the air shrugs it off, a rooted Crane or a Signature with Armor only loses balance, and it never Smashes.
_Avoid_: Splash, AoE, blast (in code and rules)

**Dumpling Avalanche**:
The Panda's Signature: Master Bao curls into a ball and rolls where his player aims, growing as he rolls. Every opponent the ball touches is struck lightly and sticks to it, carried along, until the ball bounces (off the Arena's edge, off something solid, or when its time is up) and flings them on. The ball bounces back off the edge rather than rolling over it. The pick-up and the fling are Signature strikes, so a Parry stops the ball and throws the Panda back.
_Avoid_: Rolling Ball (its old name), snowball; in code the carried fighters are "riders"

**Catch of the Day**:
The Bear's Signature: Captain Salmon casts a fishing line along his aim, hooks the first opponent it reaches, reels them in and slaps them with his salmon. The hook and the slap are Signature strikes: a Parry catches the hook, and the line snaps with the Bear thrown back.
_Avoid_: Salmon Slam (its old move), grapple, pull

**Iron Wall Charge**:
The Rhino's Signature: an unsteerable charge that plows through every opponent in its way (each struck once, shoved aside and forward), then ends in a stomp that strikes everyone around him, with a tremor (its Shockwave) beyond.
_Avoid_: Stampede (its old move)

**Monsoon Trumpet**:
The Elephant's Signature: a cone blast that pushes without draining Balance, plus a music note that flies straight along the aim and strikes a fighter it reaches. A trail of rain lasts a few seconds and makes every fighter on it slide, including the Elephant and its teammates.
_Avoid_: Trumpet (its old move), water hazard (a Hazard belongs to an Arena; the puddle comes from a Signature)

**Arena**:
A small floating platform that fighters fight on, with its own theme and one hazard. Falling off the edge is a ring-out. A Boss's arena is bigger (the boar's Bamboo Grove Shrine, about twice as wide as the others, for its charges; the Giant AI's Jade Server Shrine wider still, for its shots), and is fought on only in Boss Rush.
_Avoid_: Ring, map, level, stage, island

**Twist**:
A random happening during a round that every fighter has to deal with, such as a storm of falling coconuts, a golden peach to grab, or the Firecracker String: a little Nian runs in panic straight across the arena, bumping whoever is in its lane, and the firecracker string tied to its tail pops cracker by cracker behind it, or an Earthquake: after a rumble the ground jolts back and forth and throws everyone standing on it about, without striking anyone, so the danger is the edge, or the Hot Bao: a steaming bun lands on the fighter with the most Balance, any strike its holder lands (not one that is Parried or Dodged) passes it on, and whoever holds it when its fuse runs out is Stunned for a moment. One runs at a time, none in sudden death, and a room can switch them off: the Room's switch for them is called "Wacko mode". With Wacko mode on, the Room can also switch on **Mayhem mode**: every Twist in turn, back to back, a new one every 10 seconds instead of a random one now and then. Part of the Match simulation on every peer (ADR 0005).
_Avoid_: Event (in code, events are what the round reports to clients), random event, modifier

**Hot Bao**:
The Twist of the steaming bun passed on by landed strikes; whoever holds it when the fuse runs out is Stunned. Its holder is the fighter carrying it.
_Avoid_: Hot potato, bomb

**Hazard**:
An area of the arena that changes how fighters move or fight there, such as sand that slows them down. Some can be cut down mid-Round, like the Bamboo Grove's stalks, which fall after a few cuts and stand again next Round. The Jade Server Shrine's is the arena itself changing as the Giant AI's phases go by: outer tiles deleted (gone floor, a Ring-out like the edge) and Firewalls.
_Avoid_: Trap, obstacle

**Prop**:
A thing on an arena that fighters can knock about or break, part of its Hazard: Zen Garden's sacred stone, Hot Spring's buckets, Lantern Raft's crates, Tea House Roof's loose tiles, Frozen Pond's thin ice, Volcano Rim's boulders and Bamboo Grove's stalks.
_Avoid_: Item, object, obstacle, pickup

**Awaken**:
What a fighter does to a Prop by dashing through it (a Dodge, a dash Signature or a Flash Cut; a solid prop such as a bamboo cluster or a boulder wakes when the dash stops against it): for a few seconds the prop glows jade with its rune character burnt into it and works against that fighter's nearest opponent, such as the stone rolling at them or a bucket landing on their head. It never touches the dasher or the dasher's teammates, and each prop rests a while before it can be awakened again.
_Avoid_: Activate, trigger, power up, charge

**Ring-out**:
A fighter falling beyond the recovery window, which eliminates them from the Round. Going over the rim still leaves time to return.
_Avoid_: Death, KO, fall

**Swing**:
A charged, aimed hit that launches whatever it connects with, like a golf swing. A fully charged swing becomes a spin that hits all the way round, with longer reach, or a Flash Cut if Dodge is pressed before it is released. Released as a quick tap it is not a Swing at all but the first hit of a Combo.
_Avoid_: Shot, strike, attack (when meaning this specific move)

**Projectile**:
Release Swing inside the halfway mark to fire your fighter's projectile along your aim. The release window is 160 ms. A well-timed Parry sends it back, and it can move the Gongball's ball.

**Combo**:
Each animal's own three-hit chain, started by tapping Swing instead of charging it: a tap is the first hit, and tapping again during a hit or just after it throws the next. Hits 1 and 2 are quick, mostly drain Balance and barely move anyone (they may miss and still chain); hit 3, the finisher, knocks back, less than a half-charged Swing. Letting the moment pass, being hit, a Dodge, a Parry, a Signature or holding Swing to charge ends it. Each hit is a strike like a Swing's: a Parry turns it back and ends the Combo. Each animal's is named, such as Master Bao's Belly Bounce or Xiao Shu's Nibble Dash.
_Avoid_: Chain, string, flurry (Pouch Punch's jabs are a Signature, not a Combo), light attack

**Club**:
The golf club a fighter swings. Each animal has its own themed club; Princess Sparkle holds none: her horn is her Club.
_Avoid_: Weapon, stick, bat

**Dodge**:
A quick roll that avoids an incoming swing. Pressed at full charge it becomes a Flash Cut instead, and pressed mid-Knockback a Recovery; both share its cooldown.
_Avoid_: Roll, evade, dash

**Flash Cut**:
The move a fully charged Swing can turn into: holding the charge at full (where releasing would spin) and pressing Dodge spends it on a straight slicing dash along the aim instead. The fighter cannot be touched while it dashes and slices each opponent it passes through once, knocking them sideways off its line (weaker than a spin, but it can Smash). It stops at anything solid, can carry its own fighter off the edge, and leaves it open for a moment after. A Parry catches it like a swing. It is not a Dodge: a dodge avoids, a Flash Cut attacks.
_Avoid_: Dash, slash dash, dash attack (a "dash" is a Signature kind, such as Rhino's Iron Wall Charge)

**Recovery**:
Pressing Dodge mid-Knockback, after a short hitstun: one dash through the air toward the Arena centre, regardless of movement input, with an upward boost, to fly back from a Ring-out. A fighter knocked just past the edge can still use it until it has sunk seven metres below the rim; descent slows off the stage. It works once per time in the air (ready again on landing), needs the Dodge off cooldown and puts it on cooldown. A Smash takes it away, strong outward Knockback weakens the dash, and the fighter can be hit again during it. A fighter near the rim can grab the ledge; release and press Dodge to climb before the grip expires. It is not a Dodge: a dodge avoids, a Recovery saves.
_Avoid_: Air dodge, double jump, tech

**Ledge grab**:
A fighter using Recovery or Umbrella Glide can catch the rim just below its surface. Release and press Dodge to climb within 2.5 seconds; otherwise they fall. A hanging fighter is invulnerable until they climb or fall, and a Smash prevents the grab. After climbing, grabbing again is unavailable for three seconds; a white pulse marks the cooldown.
_Avoid_: Free save

**Flash Cut clash**:
When two opposing Flash Cuts collide, both stop and knock their fighters backward. Teammates pass through one another.

**Parry**:
A timed tap that turns a Swing, Flash Cut or Signature strike back on its attacker, knocking them back and briefly stunning them. A Parry on an Awakened Prop sends it back toward its last sender and makes it work for the parrying fighter. A missed Parry leaves the fighter briefly open.
_Avoid_: Block, brace, guard, counter, deflect

**Knockback**:
The launch a fighter gets when a swing connects: a set arc with a direction and strength, not a physics tumble.
_Avoid_: Ragdoll, push, launch (as a noun)

**Balance**:
How steady a fighter is on their feet. Hits drain it, it slowly recovers, and the lower it is the more knockback the fighter takes, ramping up steeply near zero. The HUD shows it as a percentage (100% is fully steady) on each player's round gauge.
_Avoid_: Health, HP, damage, stamina (in code and rules; "%" is only how the HUD displays it)

**Smash**:
A hit that lands on a fighter whose balance is already at zero (a swing turned back by a Parry counts, and so does a Boss's own hit: the boar's charge, the Giant AI's shots and sweeps). It launches them far higher than any normal hit, off the arena, however weak the hit was, and it always ends in a Ring-out: a Smashed fighter cannot come back down on the Arena (whatever stops its flight there, it is flung out again) and cannot Recover or catch the rim. In Golf-Fu a Smash flies over the walls (Hedges, bamboo walls, balustrades, the courtyard ring), and one that comes back down on the course is rung out where it lands. The client plays the splat gag: the fighter flies off into the sky with a twinkle, then comes back and smooshes face first against the screen. A Ring-out launched off the arena fast enough (a really strong hit) plays the gag too. If it ends the Round (no other side is left in) the smoosh is big in the middle of the screen; otherwise it is a quicker, smaller one in the screen corner nearest where the fighter flew off, so the fight stays readable.
_Avoid_: KO, finisher, fatality

**Round**:
One fight that ends when one fighter or team has Stocks left. Gongball is one timed Round: the whole Match.
_Avoid_: Game, match (a match is made of rounds)

**Stock**:
One remaining chance to fight in the Round. A Ring-out spends a Stock. A fighter with Stocks left returns at their spawn point with full Balance.

**Gongball**:
A timed team Match on a pitch: send the ball into the other team's gong, one point per gong. Walls stand behind the gongs. Along the sidelines a low rail turns the ball back in, but fighters knocked over it are rung out and return beside their own gong. A goal stops the clock: the gong rings, then everyone lines up for a Kickoff. When the clock runs out the team ahead wins; level, it goes to Golden gong. Every move works on the ball: a charged Swing chips it up (a lob trades pace for height and checks up where it lands), a Swing released while running across your aim bends it, a press of the dribble button (right click there; Ctrl stays Parry) or a Parry timed as it comes in traps it, or heads it away along your aim when it comes in the air, a fighter in its path blocks a low lob, walking carries it, holding the dribble button keeps a slow ball at your feet (a Held dribble), and each Signature has its own way with it (Rhino carries it on the horn, Kangaroo pockets it, Mouse scurries with it, Duck floats it, and so on).
_Avoid_: soccer, football (for the mode); Gong Golf (its old name)

**Dunk**:
In Golf-Fu, a lost ball: one that rolls off the fairway into the void (where a stretch has no rail) or comes down onto a lost-ball zone (a pond). A moment later it is back on the spot it was last struck from, standing still, and the shot count shows one more.
_Avoid_: Splash, out of bounds, OB, penalty

**Front-runner**:
In Golf-Fu, the fighter clearly ahead along the path (15 m or more past the next one); it carries a red lantern and can't sprint or Dodge until the others close to within 10 m.
_Avoid_: leader (in UI), rubber band

**Leg**:
In Golf-Fu, one stretch of a winding hole between bends, with the void beside it. A fighter that leaves the floor and comes down on another Leg (more than 20 m of path away from where it left) is rung out and comes back on the Leg it left.
_Avoid_: lane, section

**Bridge**:
In Golf-Fu, a straight walk across the void from one Leg to a later one. A **Plank** is a Bridge with no rails; the see-saw bridge and the dragon's back are kinds of Bridge too. A fighter rung out from a Bridge comes back at the end it stepped on from, and a ball Dunked off one at the end nearer where it was struck from.
_Avoid_: beam, chord (in UI)

**Hedge**:
In Golf-Fu, a tall wall along a Leg's edge where a far Leg comes close, so no knock, glide or dash skips the Hole. Like the gauntlet's bamboo walls and balustrades, it stops fighters at any height and keeps balls in like a rail.
_Avoid_: fence

**Koi pond**:
In Golf-Fu, water in the fairway (a plunge pool where a stream ends is one too). A ball that rolls in is Dunked; a fighter who falls in is rung out and comes back on the bank.
_Avoid_: water hazard, lake

**Stream channel**:
In Golf-Fu, running water along part of a Leg that carries balls at no less than its flow and pushes fighters downstream, usually into a Koi pond.
_Avoid_: conveyor, river (for the rule)

**Trap lantern**:
In Golf-Fu, a paper lantern gliding on a wire across or along the fairway. A ball rolling under it is caught and thrown back up the Hole to its **exit** lantern. Balls only.
_Avoid_: portal, teleporter, lantern pair

**Gong gate**:
In Golf-Fu, a gate that opens for a fixed time when its gong is struck (by a ball or a Swing), for everyone, then slams shut.
_Avoid_: switch door

**Pachinko board**:
In Golf-Fu, a slope of pegs that scatters a ball into one of the slots at its foot, each leading somewhere different (a pond, sand, a Rocket strip, a stream).
_Avoid_: plinko

**Rocket strip**:
In Golf-Fu, rockets laid across a lane that boost a ball rolling onto them and shove fighters along, then re-arm after a while.
_Avoid_: firecracker strip (Firecracker is a Boss Hazard term), boost pad

**Water wheel**:
In Golf-Fu, a turning wheel across the fairway whose paddles come down on the clock, batting balls on or back and striking fighters; you time your way through.

**Carry zone**:
In Golf-Fu, where walking over your own slow ball picks it up. Carrying it, you walk slower and can't sprint; any hit knocks it loose.
_Avoid_: dribble zone

**Carry stair**:
In Golf-Fu, Bell Temple's stone stair: its step edges stop a ball rolling up, so it must be carried up in the Carry zone over it.

**Bamboo spikes**:
In Golf-Fu, rows of sharpened bamboo across Bell Temple's Carry stair that pop up out of the floor on a beat, after a tell, knocking anyone on them back down the stair and their ball loose.
_Avoid_: spike trap

**Throw drum**:
In Golf-Fu, a taiko drum set in the fairway that throws whatever comes onto it, ball or fighter, along its line onto a far Leg; a glancing hit drops short into the gap.
_Avoid_: launch pad

**Dragon boat**:
In Golf-Fu, one of River Festival's two boats that wait at the bank, sound a horn and carry fighters and balls across the backward river, side by side.
_Avoid_: ferry

**Monks' chute**:
In Golf-Fu, the polished stone ramp beside the Carry stair. Only a full Swing on its true line climbs it; a miss rolls back past the stair's foot.
_Avoid_: ramp, kicker

**Turning courtyard**:
In Golf-Fu, a round court whose ring wall turns, lining its doors up with the way in and the way out only now and then.
_Avoid_: rotating platform

**Temple bell**:
In Golf-Fu, a great bell rung by knocking a fighter into it; its boom shakes resting balls nearby loose and Stuns the fighter who rang it.
_Avoid_: alarm

**Kickoff**:
In Gongball, the moment after a goal when everyone is set back on their starting spots and held still, with the ball on the centre spot and the team that conceded lined up beside it.

**Golden gong**:
Gongball's Sudden death: the clock ran out level, so the next gong wins.

**Held dribble**:
In Gongball, holding the dribble button (right click by default; Gongball's own button, Ctrl stays Parry): you walk a little slower with no sprint, and a slow ball right at your feet rolls there with you. Release, your own Swing (a shot), a Dodge or a hit ends it, and an opponent's Swing knocks it free for good. It never stops a fast ball nor takes one from an opponent's feet: a ball coming in needs a timed press of the button (a trap).
_Avoid_: glue, ball control

**Boss Rush**:
A Match mode in which every fighter in the Room (bots too, one alone if need be) is on one team against the Bosses, each on its own bigger arena, sharing the team Stock pool. Normally it is the Ladder: one Round a Boss, in order, and the team wins the Match by beating the last one. The Room can instead pick one Boss alone, for practice; that Match is its one Round. A Round is won when the Boss is Defeated and lost when the pool is spent and nobody is left standing, which ends the Match. No Twists, no Sudden death (ADR 0014, ADR 0021).
_Avoid_: Raid, co-op mode, PvE

**Ladder**:
Boss Rush's run up every Boss in order, easiest first and LAO-9000 last, in one Match. Each Boss is one Rung, fought as one Round on its own arena. The team Stock pool carries from Rung to Rung, plus one Stock for each Boss beaten, and every fighter stands again for the next Rung. Between Rungs a screen shows the Boss beaten, the Stocks carried over and the next Boss; every player pressing Swing or Parry skips it. The Room can start a run at any Rung, so a long run can be split over a night; nothing is saved between runs (ADR 0021).
_Avoid_: Campaign, tower, gauntlet, levels, stages

**Rung**:
One Boss of the Ladder, and the Round the team fights it in: the first Rung is the Giant Boar. A won Rung goes on to the next; a lost one ends the run.
_Avoid_: Level, stage, floor, wave

**Boss**:
The big opponent of a Boss Rush, part of the Round's simulation like the fighters but not one of them: it has health instead of Balance, is never knocked back, and has its own loop of attacks. The first is Old Bristle, the Giant Boar, fought in the Bamboo Grove Shrine; the second Master Eight-Iron, the Giant Octopus, on the Drifting Junk; the third Lady Lung, the Pearl Dragon, over the Sea of Clouds; the fourth the Marionette Nian on the Shadow Puppet Stage; and last LAO-9000, the Giant AI, in the Jade Server Shrine. Each is a Rung of the Ladder, or the Room picks one alone. A Boss that runs out of health is Defeated.
_Avoid_: Enemy, monster, mob, NPC; "health" is only for a Boss (fighters have Balance)

**Giant Octopus**:
Master Eight-Iron, a Boss: a snobbish golf pro clinging to the stern of the Drifting Junk, its head over the rail and four tentacles gripping the rail, each holding a golf club, with a caddy bag of spare clubs on its back. It never walks; a tentacle moving to another grip spot lets go, sinks and slithers along the hull outside the rail, and rises there. It practice-swings (its Telegraph: the arc marked on the deck) before each big club swing, Heaves the deck, and spits Ink blobs. A Club clash knocks a club out of a tentacle, which is then bare and can be severed; Caddy crabs bring it fresh clubs; a returned shot in its face (a golfed-back barrel past its Goalies, or a chip shot) Stuns it. Strikes on an armed tentacle or its head outside an opening bounce off ("BLOCKED"). Its fight has a front nine and a Back nine, and it says Taunts like the Giant AI's, as a prim golf pro.
_Avoid_: Kraken, squid (in code: `octopus`, `OctopusBoss`)

**Marionette Nian**:
A Boss: the New Year beast of legend (a lion-like head, one horn, a big grin, a shaggy mane) rebuilt as a giant brass-and-lacquer marionette on the Shadow Puppet Stage, silent and jerky, worked from the sky on five green Strings by LAO-9000. Every attack shows first as its shadow on the paper screen (the Shadow Telegraph): a claw swipe, a stomp with a small Quake ring, a horn charge along a lane, a Puppet dance. Like the Nian of legend it fears loud noise: a Firecracker burst near it makes it Flinch. Cutting all five Strings Defeats it, whatever its health; then a huge green eye opens in the clouds above the arena.
_Avoid_: Lion dance, dragon, puppet boss (in code: `nian`, `NianBoss`)

**String**:
One of the Marionette Nian's five green cables (front legs, hind legs, head), a Part: a strike that reaches its limb hurts it in full. Cut, it stays cut, its limb flops limp and that limb's attack is gone (a front leg's swipe, a hind leg's stomp, the head's horn charge).
_Avoid_: Wire, thread, rope (a Cable lash is a loose cable, not a String)

**Shadow Telegraph**:
The Marionette Nian's Telegraph: its shadow on the Shadow Puppet Stage's paper screen strikes each attack's pose a beat before the puppet snaps into it and strikes. Read the shadow, dodge the puppet.
_Avoid_: Preview, ghost

**Puppet routine**:
The Marionette Nian now and then chains two or three moves back to back (say a swipe with each front leg, then a stomp), each from a String still on. Its shadow first acts out every pose of the routine in turn (the routine's rehearsal), then the puppet strikes them one after another with only short gaps between.
_Avoid_: Combo (a fighter's string of hits), chain, sequence

**String jerk**:
The Marionette Nian's answer when a String is struck: unless that limb answered only a moment ago (or the Nian is flinching), the limb twitches (its Telegraph: the puppet's limb and its shadow twitch, a ring is marked on the floor round where it stood and closes in, and a creak) and then jerks, a strike on every fighter still inside that ring, wherever the Nian has moved meanwhile. Strike once and step out of the ring, Dodge it, or Parry it to turn it back into its own String. A cut String never jerks.
_Avoid_: Lash (that is the Cable lash), counter, riposte

**Lying shadow**:
In its Rage, LAO-9000 now and then cheats: the Nian's Shadow Telegraph (and the whole tell) shows one pose, then shortly before the blow the shadow switches to the true pose with a green flicker on the paper. Watch for the flicker.
_Avoid_: Feint (a fighter's move), fake-out

**Firecracker**:
A bundle of firecrackers on the Shadow Puppet Stage, part of its Hazard, appearing at set moments and spots. A Swing, projectile or Signature golfs it, flying like the Gong Golf ball; it goes off where it lands, on hitting the Marionette Nian or when its fuse runs out, shoving fighters near it (a Shockwave, not a strike).
_Avoid_: Bomb, explosive, grenade

**Landing mark**:
Where a golfed Firecracker will burst, drawn on the Shadow Puppet Stage: a dotted arc down to a ring the size of its burst, with a glowing ring inside that tightens as its fuse runs out.
_Avoid_: Target, reticle

**Sweeping curtain**:
Part of the Shadow Puppet Stage's Hazard: now and then (rarely before the Marionette Nian's Rage, often in it) a lane across the stage is marked, then a red theatre curtain sweeps across it toward the centre and shoves every fighter it reaches (a Shockwave, not a strike). Its shove never carries anyone off the stage.
_Avoid_: Wall, wave, sweep attack

**Flinch**:
The Marionette Nian's opening: a Firecracker going off near it startles it for a few seconds, dropping whatever it was doing, and every strike does full damage. It cannot flinch again for a moment after.
_Avoid_: Stun (for the Nian), scare

**Puppet dance**:
The Marionette Nian's spinning dance, sweeping its limbs all round it a few times. Back off out of its reach, or make it Flinch first.
_Avoid_: Spin attack, whirlwind

**Cable lash**:
In the Marionette Nian's Rage, a loose green cable whipping down from the sky (LAO-9000's, not the puppet's) across a lane of the arena, marked first; whoever stands in it is knocked aside.
_Avoid_: Whip, laser

**Club clash**:
The Giant Octopus's opening, a test of timing: any Swing (or other strike) that meets a swinging club within the window around its landing (a timing ring closes on the landing spot and turns gold in the window; the club glows while it swings) knocks the club out onto the deck and leaves the tentacle bare. A charged Swing also Stuns the octopus a moment (the big clash); an uncharged one, or a Parry whose window covers the landing by a fighter within reach of the club, only sets it reeling (a small clash). Two fighters clashing the same swing Stun it twice as long. Mistimed, it is just a hit on the fighter. The fight's first swing is the **lesson swing**: a slower Telegraph and a "CLASH IT!" prompt on the HUD, back again whenever the team has gone a few swings without a clash.
_Avoid_: Parry (a Parry is a fighter's guard), counter

**Bare tentacle**:
A Giant Octopus tentacle with no club, after a Club clash or a Parry disarm: it is a Part that strikes can sever, gone for the fight, but it lashes out harder than a club swing, by turns a Tentacle sweep and a Tentacle slam. A Caddy crab brings it a spare club, while the bag has any.
_Avoid_: Disarmed arm, weak point

**Goalie**:
A Giant Octopus tentacle still holding its club that catches a barrel golfed back at its face and swats it away, harmless. It covers the barrel's path when, seen from the octopus's head, its end lies close to the barrel's line in; only a barrel past bare or severed tentacles gets through.

**Caddy crab**:
A small crab that scuttles out of the Giant Octopus's caddy bag carrying a spare club, a moment after a tentacle goes bare, and runs along the deck by the rail to it: when it arrives, the tentacle re-grips.  It nips any fighter in its path (a small knock). A Swing or Combo hit knocks it far, usually overboard, club and all. In its Rage they come two at once. Never a fighter, only a light strike target.
_Avoid_: Minion, add, pet

**Tee shot**:
The Giant Octopus's shot from the fight's start, every few seconds alongside its other moves (faster in the Back nine and its Rage): it tees up a barrel by its head and waggles (its Telegraph: the lane marked across the deck), shouts "Fore!" and drives the barrel down the lane, striking every fighter in its path. A fighter's Swing on the barrel golfs it back into its face: damage, and a short daze when strikes do full damage. In its Rage, two or three barrels at once in a fan.
_Avoid_: Barrel roll, projectile (a fighter's Projectile is its own)

**Parry disarm**:
Any Parry by a fighter the Giant Octopus's club is landing on (or within reach of it), anywhere in the Parry, with no timing ring to meet: the club is knocked loose and the tentacle is bare, as by a small Club clash (no Stun). A Swing clash stays the bigger reward.
_Avoid_: Parry clash, block

**Tentacle sweep**, **Tentacle slam**:
A Bare tentacle's two attacks, by turns, each Telegraphed on the deck. The sweep crosses a wide fan and knocks fighters hard toward the rail; the slam comes down along a long strip, and its shockwave knocks fighters beside it off Balance.
_Avoid_: Slap (its old, weak attack)

**Chip shot**:
The Giant Octopus's putt at the fighter farthest from it, every few seconds alongside its other moves: a short aim line (its Telegraph), then a golf ball rolls along it. A Parry or a Swing sends the ball back into its face.
_Avoid_: Bullet, projectile

**Tentacle grab**:
A Giant Octopus move: a tentacle rears over a circle where a fighter stands (its Telegraph), then grabs whoever is in it and drags them toward its beak to bite and fling them. Teammates striking that tentacle free them; a Dodge slips the grab.
_Avoid_: Grapple, hold

**Wave** (on the Drifting Junk):
While the Giant Octopus's Heave leans the deck far enough, a wave builds over the low rail (its Telegraph: the low side marked) and washes over it, shoving fighters there toward the sea. A team holding the high side keeps the waves off.
_Avoid_: Tsunami, splash

**Back nine**:
The Giant Octopus's second phase, below 60% of its health, opened by an Interlude: it changes clubs (its caddy bag refilled), announces "Back nine. Now we play properly.", the Drifting Junk's cargo crates come loose (sliding downhill in every Heave; the arena's part), and its Tee shots come faster. Its first phase is the front nine.
_Avoid_: Phase 2, second half

**Heave**:
The Giant Octopus pulling one rail of the Drifting Junk down with two tentacles (its Telegraph: they tense on the rail): the deck tilts toward that side and everyone on it slides downhill toward the sea, harder the steeper it gets. Fighters standing on the high side weigh it back level, the faster the more of the team is there. Weaker with every severed tentacle.
_Avoid_: Tilt attack, capsize

**Ink blob**:
A glossy black blob of toxic ink the Giant Octopus rears and spits, arcing through the air onto a target circle (its Telegraph) where a fighter stood ("the rough"). The splat strikes everyone under it (a Balance drain and a knock outward, a Smash on a drained fighter); the round puddle it leaves spreads out, slows whoever stands in it, as a Mud puddle does, drains their Balance steadily (never a Smash by itself) and shrinks as it dries.
_Avoid_: Ink fairway (its old form), ink trap, oil slick

**Giant AI**:
LAO-9000, Boss Rush's third Boss: a towering curved wall of screens across the back of the Jade Server Shrine (a bigger arena still, radius 18, its Crumbling rim deleted a ring a phase), its face spread across the middle screens; it never walks. It opens with a Speech, then fires Patterns of terminal glyphs, commands, scan lines and scrolling output from its screens, and Overheats after its big ones. A Parry sends its shots back into it, which always hurts it; a charged Swing can Bat a glyph back. Its Parts break, its plugs can be pulled, and its arena changes with each phase.
_Avoid_: Robot, computer boss, final boss (in code: `ai`, `AiBoss`)

**Screen wall**:
The Giant AI's body: the arc of monitors across the back of its arena, solid from its face out past the rim. Strikes reach it wherever it is nearest; each Pattern leaves from its own screens (its mouth, its eyes, its side screens).
_Avoid_: Monitor, body (alone)

**Pearl Dragon**:
Lady Lung, a Boss: a long, vain, playful cloud dragon (jade and gold, whiskers, a flame mane) circling high over the Sea of Clouds, out of every strike's reach, chasing her Pearl. Wherever a fighter's strike leaves the Pearl she Dives at it; at a Pearl sunk in a Pearl hole she Crashes into a Bridge, her opening. Holding the Pearl she fires Pearl bolts; she also sweeps her tail through a marked arc and gives Cloud puffs, and her Thunder imps throw lightning orbs from the drifting clouds. Now and then her Pearl flickers with green glyphs.
_Avoid_: Serpent, wyrm (in code: `dragon`, `DragonBoss`)

**Pearl**:
The Pearl Dragon's glowing orb, struck like the Gong Golf ball (Swings, projectiles and Signatures send it golf-style, harder with more charge). Placing it is the whole fight: where it comes to rest decides where she Dives. Left alone too long, she swoops and takes it anyway; in her claw, strikes on the claw shake it loose.
_Avoid_: Ball, orb (in UI)

**Dive**:
The Pearl Dragon's swoop at her Pearl down a straight lane, its Telegraph the lane glowing on the floor; a fighter in the lane is hit. In the open she grabs the Pearl and flies off; at a Pearl sunk in a Pearl hole she misses, overshoots past the rim and Crashes. In her Rage each landing gets two: a pass, then the real one.

**Pearl hole**:
One of ten round openings like golf holes, evenly all round just inside the Sea of Clouds' main floor rim (moving in with the Crumbling rim): a little cloud vortex, a bit bigger than the Pearl, curls of cloud swirling into a dark opening onto the sky. Only one counts at a time, the Target hole. A Pearl a fighter struck, rolling slowly into the Target hole, drops in and stays; the Pearl Dragon dives for it, misses, and Crashes into a Bridge. Her crash pops the Pearl back out. Any other hole spits the Pearl back out, harmlessly. Fighters walk over a hole as over the floor.
_Avoid_: cup, pit (in UI)

**Target hole**:
The one Pearl hole that counts, drawn at random (by the Pearl Dragon's own seeded draw) at the start of the fight and again each time she rises from a Bridge: never the same one twice running, nor the one nearest the Pearl. It is to glow, so players can tell it from the others.
_Avoid_: flag, goal, the right hole (in UI)

**Bridge**:
The Pearl Dragon's body lying across the void after a Crash, from the floor out to her head past the rim (often onto a drifting cloud): it is floor, a narrow strip fighters run along to strike her head (in full, she is Stunned) and whiskers. Her lift-off's Telegraph (her body glows and ripples tail to head) warns that it is going; anyone still on it then falls.

**Pearl bolt**:
A slow glowing orb the Pearl Dragon fires from the Pearl in her claw (three at once in her Rage). A Parry sends it back into her, which hurts; a charged Swing Bats it back, a little. A gentle rehearsal of the Giant AI's shots.

**Cloud puff**:
The Pearl Dragon blowing on a drifting cloud (its Telegraph: she draws breath, the cloud ringed): it speeds off away from the main floor, so its riders must hop off.

**Cloud wave**:
A low wall of storm cloud the Pearl Dragon's tail sweep sends rolling across the whole main floor as it ends (two in her Rage): its front knocks over every fighter on the main floor it rolls past, however far away. Dodge into it (the Dodge's invulnerable frames let it pass) or stand on a drifting cloud, which it rolls under.
_Avoid_: Shockwave, ripple (in code: `wave`)

**Streak**:
The Pearl Dragon's mark-and-dash move: she marks one fighter (a crimson ring closing in round it), then streaks edge to edge across the main floor through it, three passes (four in her Rage), each through it from a new point on the rim at a new angle (never back and forth along one line), its lane shown first. Her whole body follows her head down the lane, so step or Dodge out of the lane. Not the Giant AI's Lock-on.
_Avoid_: Lock-on (that is the Giant AI's), charge (the boar's) (in code: `dash`)

**Thunder imp**:
A small cloud sprite riding one of the Pearl Dragon's drifting clouds (one each): after its Telegraph (it trembles, its spark swells, a gold ring under it) it throws a slow lightning orb at a fighter. A strike, or its own orb Parried or Batted home, knocks it off its cloud; it comes back once she has flown a while. It holds its fire while she lies Stunned. Not a Boss or a Part: it has no health.
_Avoid_: Minion, mob (in code: `imp`, `DragonBoss.Imp`)

**Drifting cloud**:
On the Sea of Clouds, a flat patch of cloud at floor height drifting slowly on a fixed path round the main floor, near enough at times to step onto and ride. Off every cloud is the void.

**Part**:
A piece of a Boss that breaks: the Giant AI's two side screens, two cooling fans and its antenna; the Giant Octopus's Bare tentacles; the Pearl Dragon's two whiskers (one broken: her Dives are wider but slower; both: she lets go of the Pearl sooner); the Marionette Nian's five Strings. A Part takes strikes in full even when the AI is guarded, and breaking one changes the fight (a side screen's Patterns stop, the left fan brings Overheats sooner, the right fan makes them longer, the antenna slows its Lock-on). Not a Prop: Props belong to an arena.
_Avoid_: Weak point, component

**Bat**:
Knocking one of the Giant AI's plain glyph shots back into it with a charged Swing or a projectile, for a little damage: a weaker Parry return. Commands and Lock-on shots still need a Parry.
_Avoid_: Deflect, reflect

**Plug**:
One of the Giant AI's power cables' ends on the floor. A fighter standing on it, still, holding Parry pulls it after about a second and a half; two pulled close together cut its power (a Power out: a few seconds with its guard down, separate from an Overheat). Plugs go back in after a while, and stay locked for a while after a Power out.
_Avoid_: Socket, outlet

**Pop-up ad**:
In the Giant AI's phase 2 on, a big ad window floating over part of its arena, hiding what is under it for everyone; a strike on its [X] closes it.
_Avoid_: Banner, popup (in UI)

**Ctrl+Z**:
The Giant AI's phase 3 rewind: after a Telegraph showing each fighter's ghost, every fighter standing in play snaps back to where it was a second ago.
_Avoid_: Undo, rewind (as its name)

**Firewall**:
In the Giant AI's phase 3, a solid lane of fire across its arena from its screen wall to the rim, splitting the floor into sections for a while; no fighter walks or strikes across one.

**Desperation**:
The Giant AI below a tenth of its health: a blue-screen countdown in which it fires Patterns two at a time and its guard cracks. Finished in time, it is Defeated; if the countdown runs out it restores from backup to a quarter of its health, once.
_Avoid_: Rage mode, enrage

**Shutdown**:
The Giant AI's Defeat, played out before the team's win: its screens flicker, a "Shutting down..." bar fills, it types its last words and the screens go dark one by one.
_Avoid_: Death animation, cutscene

**Speech**:
The Giant AI's opening lines before its fight, typed out on a terminal while the countdown waits. Every player pressing Swing or Parry skips it.
_Avoid_: Cutscene, intro, monologue

**Taunt**:
A line a Boss says to mock the fighters during its fight, without stopping play. The Giant Octopus's are a prim golf pro's, written on a scorecard strip at its moments (a BLOCKED strike, a Club clash, a sever, a crab, a Tee shot, the Back nine...). The Giant AI types its own (and, during the Marionette Nian's fight, short lines as the puppet slips from its grip: at the start, a String cut, the Nian's Rage, a Flinch and a fighter the Nian knocks off, then its green eye's line as the Nian collapses; those are picked on each player's own screen): at each new phase, a Ring-out, the team's last Stock, its Lock-on hitting or coming back, an Overheat, a Reboot, low health, a Part breaking, a Plug pulled, a Power out, tiles deleting, Firewalls, Pop-up ads, Ctrl+Z, its Desperation, a restore from backup, and either side's defeat. Its are shown on a terminal strip on the HUD. Either way the simulation picks the line, so everyone sees the same.
_Avoid_: Quip, bark, voice line (a Taunt may have one)

**Rage**:
A Boss's last, fiercest stretch, called out on the HUD. The Giant Boar's starts below 30% of its health: every charge is a Rampage, every wind-up flings mud, it Ground Pounds more (three Quake rings) and shakes off a stun sooner. The Giant AI's is its last phase, below 20% (its Desperation, from branch ai-v2, is to follow it below 10%): its quickest shots and shortest Telegraphs, a scan line with every fan and spiral, its smallest floor, and it opens with its biggest Lock-on (ten shots at each fighter). The Pearl Dragon's starts below 30%: two Dives for each landing of the Pearl, Pearl bolts in threes, fire clouds left burning behind her tail sweep and two Cloud waves, four-pass Streaks, shorter rests, quicker Thunder imps, and far fewer laughs. The Marionette Nian's starts below 30% or with two Strings left: its Strings are yanked harder (shorter Shadow Telegraphs, quicker moves), Cable lashes whip down and Firecrackers come more often. The Giant Octopus's starts below 30%: it is outraged (one eye flickers green a moment), stops practice-swinging (shorter Telegraphs), swings two clubs at once, Heaves more often, its Caddy crabs come in pairs and its Tee shots fan out.
_Avoid_: Enrage, berserk, phase 4 (in UI)

**Ground Pound**:
One of the Giant Boar's moves: it rears up (its Telegraph), slams the ground and sends a Quake ring rolling out across the floor (three in a row in its Rage).
_Avoid_: Stomp, ground smash (a Smash is something else)

**Quake ring**:
The ring of shaking ground a Ground Pound sends out. It knocks every fighter on the ground it crosses outward once; a Dodge rolled in through it clears it, and one rolled away from it is caught once the Dodge ends.
_Avoid_: Shockwave (that is a Signature's shove), wave

**Feint**:
A Giant Boar wind-up that ends in a short, harmless lurch instead of a charge, followed at once by a quick second wind-up at whoever it picks then.
_Avoid_: Fake, bluff

**Rampage**:
The Giant Boar's charge in its Rage: several in a row, each skid at the edge going straight into a short wind-up for the next. Baiting it into a Stump ends it.
_Avoid_: Combo (a Combo is a fighter's), frenzy

**Mud puddle**:
What a mud glob the Giant Boar flings in its Rage leaves where it lands (the landing spot is ringed as it falls; a fighter still there is hit). Every fighter standing in it is slowed, as by a Cheese Puddle, until it dries.
_Avoid_: Mud trap, swamp

**Crumbling rim**:
As a Boss loses health, its arena's floor shrinks in steps: a warning, then the rim crumbles inward slowly enough to walk away from it. Anyone still standing past the new rim falls, as off any edge. The Giant AI deletes a ring at each phase; planks break off the Drifting Junk's rail at two thirds and one third of the octopus's health, and floor boards off the Shadow Puppet Stage at two thirds and one third of the Marionette Nian's; the boar's Grove crumbles at two thirds and one third of its health, never past a Stump; the Sea of Clouds' main floor thins away at two thirds and one third of the Pearl Dragon's health (the drifting clouds stay).
_Avoid_: Shrinking arena, closing ring (Sudden death shrinks the arena too, but to end a Round)

**Interlude**:
A Boss's short pause at the start of a new phase. The Giant AI's: it types its phase Taunt on its screen while a light, telegraphed sprinkle of glyphs keeps everyone moving, then fires its next Pattern. The Giant Octopus's opens its Back nine.
_Avoid_: Cutscene, phase transition

**Pattern**:
One of the Giant AI's attacks, borrowed from shoot-'em-ups: a Fan of glyphs, a Spiral, a Volley of commands at one fighter, a Scan line with a gap, a Wall of output with safe lanes, a Loading bar, Pop-up ads, Ctrl+Z, or its Lock-on. Plain Patterns come between big ones (the Lock-on and the Wall), and an Overheat follows a big one.
_Avoid_: Attack pattern, bullet pattern, wave (a fan fires in waves)

**Telegraph**:
What a Boss shows before an attack lands, so it can be read and dodged: the boar's glowing lane, the Giant Octopus's practice swing (its arc marked on the deck), its tensing tentacles before a Heave, the Pearl Dragon's glowing dive lane, tail arc, ringed cloud, the Streak's crimson mark and lanes, the Cloud wave's rolling front, her body rippling before lift-off and her Thunder imps' swelling sparks, the Marionette Nian's shadow on the paper screen (its Shadow Telegraph), the Giant AI's typed command, its aim lines, lock rings and each sweep's start line, gaps and safe corridors. Every Pattern has one.
_Avoid_: Warning, tell, wind-up (the boar's wind-up is its Telegraph)

**Lock-on**:
The Giant AI's signature Pattern: homing shots at every fighter on a beat, each for its own fighter only (it passes the others): one each in phase 1, then three, five, and ten in its Rage. Each must be Parried in turn; Parried, it flies back and hurts the AI; missed, it hits hard (two misses drain a fighter, and the next is a Smash). A shot passes its fighter while it is still flying from a hit, and a Dodge also gets out of its way.
_Avoid_: Homing missile, target lock

**Overheat**:
The Giant AI's opening, after each big Pattern: its screens go blue, its shots and sweeps vanish, and for a few seconds every strike does full damage; then it Reboots. Longer if every Lock-on shot came back to it. The Giant AI's counterpart of the boar's Stunned.
_Avoid_: Stun (for the AI), crash, vulnerable

**Team Stock pool**:
The spare Stocks a Boss Rush team shares (4 to start). A fighter rung out comes back if the pool has a Stock to spend; once it is empty, a fighter rung out is out for the Round. On the Ladder what is left carries to the next Rung, plus one Stock for the Boss beaten.
_Avoid_: Lives, shared lives

**Stump**:
A solid bundle of cut bamboo on the Bamboo Grove Shrine, part of its Hazard. Fighters cannot pass through one, but Swings pass over it and strikes never break it. The Giant Boar charging into one at speed Crashes and is Stunned; after three crashes the stump splinters and is gone for the Round.
_Avoid_: Obstacle, pillar, cover (it is bait)

**Stunned**:
A Boss dazed after crashing (the boar into a Stump; the Pearl Dragon lying as a Bridge, until she lifts off), or the Giant Octopus hit in the face by a returned shot (its head flops onto the deck) or for a moment after a Club clash: for a few seconds it does nothing and every Swing, projectile, Signature and Shockwave deals its full damage, the team's opening. Outside it, strikes barely scratch it. A Fighter can be Stunned too, by the Hot Bao or by ringing Golf-Fu's Temple bell: for a moment it cannot move, swing, parry, dodge or use its Signature, and is struck as normal.
_Avoid_: Vulnerable, weak point, stagger; a fighter turned back by a Parry is "stunned" only in code (parry_stun_left)

**Sudden death**:
The late phase of a round in which the arena's edges crumble inward until a winner is forced. It comes later the more Stocks each fighter has.
_Avoid_: Overtime, shrink

**Draw**:
A round where the last fighters ring out at effectively the same moment. Nobody scores and the round is replayed.
_Avoid_: Tie

**Match**:
A series of rounds among the same players. The first fighter to win 3 rounds wins the match.
_Avoid_: Game, session, set

**Team**:
One of the two sides in a Room's Teams mode (2 vs 2): Team Red and Team Jade. Teammates cannot strike, Shockwave or drain each other's balance (swings, signatures, shockwaves, parries), though overlapping bodies still push apart (see ADR 0006), a team wins the round once every fighter of the other team has been rung out, and the match goes to the first team to win 3 rounds. The Room's other mode is Free-for-all.
_Avoid_: Squad, side, alliance, party

**Bot**:
A fighter the Host plays by itself, added to a Room with "Add bot" to fill a free place. It shows up in the Room and the HUD like a player's fighter. Each plays at a level, Easy, Normal or Hard (docs/bot-difficulty.md): one level for all of a Quick match's bots, chosen per bot in a Room.
_Avoid_: AI, CPU, NPC

**Training**:
A Room with one person and a Dummy, played as a practice Match: its Round never ends, there is no Sudden death and no Twists, and a fighter rung out stands again on its spawn spot a moment later (ADR 0012).
_Avoid_: Practice mode, sandbox, free play

**Dummy**:
The Bot in Training, Master Bao, which stands still, swings at whoever is in reach, fires its Projectile at them, practises Flash Cuts on them, Parries everything, or fights back like any Bot.
_Avoid_: Target, sparring partner (a "partner" sounds like a teammate)

**Room**:
A private space on a Host, joined by its address or a short code, where a group of friends plays matches together.
_Avoid_: Lobby, server, session, party

**Host**:
Whatever runs a Room: the game of the player who hosts it, or a dedicated server. Every player's inputs go through the Host, which passes them on to everyone, keeps the Match's clock and has the last word when inputs come late or players' games disagree (ADR 0011).
_Avoid_: Server (unless it is the dedicated one), owner, leader

**Rollback**:
How every player's game shows the Match without waiting for the others' inputs: it guesses them, and when the real ones arrive and differ it goes back to that moment and plays it forward again (ADR 0011).
_Avoid_: Resim, rewind, prediction (prediction is the guessing part)

**Spectator**:
A player whose fighter has been rung out and is watching the rest of the round.
_Avoid_: Ghost, dead player

**Binding**:
A key, mouse button, gamepad button or trigger that does one action (Swing, Dodge, Parry, Signature, the match menu, and on the keyboard the four move directions). Each action has up to two per device (keyboard and mouse; gamepad), set on the Controls tab of the Settings. One binding does one action per device: giving it to a second action is a conflict until the player moves it. On a gamepad the sticks are not bindings: the left one moves, the right one aims.
_Avoid_: Keymap, hotkey, mapping

**Aim assist**:
On a gamepad, the aim when the right stick is idle: the fighter faces the way it moves, turned to a near opponent roughly ahead (any side when standing still). A client setting; the simulation only sees the resulting aim.
_Avoid_: Auto-aim, lock-on, targeting
