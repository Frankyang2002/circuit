# PowerGrid MVP Specification

## 1. Project Summary

PowerGrid is a grid-based network management game inspired by Mini Metro.

The player builds a directed electricity network connecting generators, transformers, junctions, and power-consuming buildings.

Electricity is represented as moving packets with different colours and shapes. Each packet belongs to an energy tier. Higher-tier packets take longer to generate but move faster through wires.

The main strategic decision is whether to:

* Generate the exact packet required and send it directly.
* Send a faster high-tier packet over a long distance and transform it near its destination.
* Use specialised generators near particular groups of sinks.
* Share wires to save limited infrastructure while risking congestion.

The MVP should prioritise clarity, stable architecture, and a playable core loop over additional features.

---

# 2. Core Gameplay Loop

1. The player begins with one general generator.
2. New sinks appear with an initial powered period.
3. When a sink's powered period expires, it creates one demand request.
4. A central dispatcher finds a valid generator, transformer path, and wire route.
5. The selected generator queues production.
6. The packet travels along its assigned route.
7. Transformers modify the packet's energy tier when required.
8. The sink receives the correct packet and becomes powered again.
9. Delivered packets contribute toward progression and level completion.
10. If a sink does not receive power before its failure timer expires, the run ends.

---

# 3. Energy Packets

Electricity is represented as visible packets.

Each tier has:

* A unique colour.
* A unique shape.
* A production time.
* A movement speed.
* A matching sink type.

The order of tier is green -> blue -> cyan -> orange -> red from lowest to highest, this is for transformers to understand moving up and down

The following are the shapes, the colour and their respective sink
* Green circle -> House
* Cyan diamond -> Office
* Blue shape -> Business
* Orange shape -> Industry
* Red hexagon -> Data Center



Exact shapes and balance values can be adjusted later.

## Packet Rules

* Higher-tier packets take longer to generate.
* Higher-tier packets move faster.
* Lower-tier packets are faster to produce but move more slowly.
* A sink only accepts its matching packet tier.
* Packets cannot pass or overtake each other.
* Packets follow a fixed assigned route.
* Packets do not choose directions independently at junctions.
* One packet fulfils one demand request.
* Packets are not duplicated by branches.
* Packets may wait when downstream infrastructure is blocked.
* Packets are destroyed if their route becomes invalid.

---

# 4. Grid and Placement

The game uses a visible grid for placing infrastructure and calculating wire usage.

## Placement Rules

* Wires are one-way.
* Wire direction must be visually clear.
* Generators may only have outgoing connections.
* Sinks may only have incoming connections.
* Transformers may have incoming and outgoing connections.
* Junctions may have incoming and outgoing connections.
* Branching and merging are allowed.
* The network may not contain directed loops.
* Invalid loop-forming connections must be prevented before placement.
* When a proposed wire creates a loop, highlight the proposed wire and the affected cycle.
* Invalid placement must not damage the existing network.

## Internal Graph Representation

The visual network should be represented internally as a directed graph.

Node types:

* Generator
* Sink
* Transformer
* Junction

Wire segments are directed graph edges.

If a player branches from or merges into the middle of an existing wire, automatically create an internal junction node.

The graph simulation must remain separate from the scene visuals where practical.

---

# 5. Wires

Wires are limited resources.

The player must choose between:

* Direct routes using more wires.
* Shared routes using fewer wires but creating congestion.
* Transformer routes using additional infrastructure.
* Long routes that benefit from higher-tier packets.

## Wire Behaviour

* Packets move along wires using parametric path movement.
* Do not use physics bodies for packet movement unless necessary.
* Packets maintain minimum spacing.
* Packets cannot overtake.
* A packet may only enter a wire if there is enough space at its entrance.
* If the next wire is unavailable, the packet waits.
* Congestion must propagate backwards through the network.
* Each player-created connection consumes wire resources.
* Internal wire splitting caused by automatic junction creation should not unexpectedly consume extra player resources.

## Wire Deletion

When a wire is deleted:

* Packets travelling on the deleted route are destroyed.
* The associated demand request becomes unassigned.
* The request immediately attempts to find another valid route.
* The sink's failure timer does not reset.
* Lost generation time is not refunded.

---

# 6. Branches and Merges

## Branches

At a branch:

* The packet follows its stored route.
* The packet does not choose an output based on proximity or local rules.
* If the required output is blocked, the packet waits.

## Merges

At a merge:

* Packets physically queue on incoming wires.
* The outgoing wire admits one packet when enough space exists.
* Active incoming branches use round-robin arbitration.
* Empty branches are skipped.
* Each outgoing edge manages its own eligible incoming queues.
* A blocked packet for one output should not block packets using a different output.

Do not implement advanced urgency prioritisation for the MVP.

---

# 7. Generators

## General Generator

The player begins with one general generator.

The general generator:

* Can produce any unlocked packet tier.
* Has a limited production queue.
* Has a limited number of production slots.
* Produces higher tiers more slowly.
* Only releases completed packets when their assigned output wire is available.

The generator should preferably have a small output buffer or completed-packet slot.

## Specialised Generators

Specialised generators may appear as major rewards.

A specialised generator:

* Produces one specific packet tier.
* Produces its native tier faster than a general generator.
* Provides local production near matching sinks.
* Only has outgoing connections.

---

# 8. Transformers

Transformers change packet energy tiers.

## Transformer Types

* Step-up transformer: increases a packet by one tier.
* Step-down transformer: decreases a packet by one tier.

Each transformer has:

* A fixed conversion direction.
* A fixed input tier.
* A fixed output tier.
* A processing time.
* An input capacity.
* A processing slot.
* An output capacity.

A transformer only releases a converted packet if its assigned output wire has space.

If the transformer is blocked:

1. Its output fills.
2. Processing stops.
3. Its input fills.
4. Incoming wires congest.
5. Congestion propagates backwards.

## Transformer Rewards

A transformer major reward offers one of three bundles:

* Balanced pair: one step-up and one step-down transformer.
* Step-up pair: two step-up transformers.
* Step-down pair: two step-down transformers.

The balanced pair must appear before specialised double-up or double-down rewards become available.

Each transformer initially changes power by one tier.

Future upgrades may improve:

* Conversion speed.
* Input capacity.
* Output capacity.
* Parallel conversion.
* Multi-tier conversion.

Multi-tier transformers are not required for the first implementation.

---

# 9. Sinks and Demand

Sinks are buildings that consume one specific packet tier.

Examples may include:

* Houses
* Businesses
* Offices
* Industry
* Data centres

Each sink has:

* Required packet tier.
* Powered duration.
* Initial powered duration.
* Failure waiting time.
* Current state.
* One active demand request at most.

## Sink State Flow

1. Powered
2. Requesting
3. Critical
4. Supplied or failed

## Demand Rules

* New sinks begin with an initial powered period.
* Initial powered periods should be slightly desynchronised.
* While powered, a sink does not pre-request power.
* When its powered timer reaches zero, it creates one demand request.
* The sink then begins its failure countdown.
* When a matching packet arrives, the sink becomes powered again.
* If the failure countdown reaches zero, the run ends.
* A sink must never create duplicate requests.
* Route destruction reuses the same demand request rather than creating a second one.
* The failure timer does not restart when a route changes.

For MVP desynchronisation:

* Randomise initial powered time by approximately ±20%.
* Optional small permanent timing variation may be added later.

---

# 10. Demand Requests

Every demand request must have a unique ID.

Suggested request states:

* UNASSIGNED
* RESERVED
* PRODUCING
* IN_TRANSIT
* DELIVERED
* CANCELLED

A request stores:

* Request ID
* Sink ID
* Required packet tier
* Failure deadline
* Assigned generator
* Assigned route
* Current state

Only unassigned requests may be claimed.

When a route becomes invalid:

* Destroy the associated packet if already in transit.
* Cancel the generator job if production has not completed.
* Return the request to UNASSIGNED.
* Immediately search for a replacement route.
* Preserve the original sink deadline.

---

# 11. Central Dispatcher

A central dispatcher manages all active demand.

Responsibilities:

* Receive demand requests from sinks.
* Prevent duplicate fulfilment.
* Search for valid source-and-route combinations.
* Include transformer conversions in pathfinding.
* Estimate delivery time.
* Reserve the selected generator and route.
* Queue the production job.
* Reassign requests when routes become invalid.

Sinks should not directly command generators.

Generators should not independently decide which sinks to supply.

---

# 12. Pathfinding

The network is a directed acyclic graph.

Pathfinding should search for valid source-and-route combinations rather than only the geographically closest source.

The route state must include:

* Current node
* Current packet tier

Suggested state representation:

`(node_id, energy_tier)`

Transformers create transitions between energy-tier states.

Example:

`(transformer_id, blue) -> (transformer_id, orange)`

## Route Search

Backward search from the sink is recommended.

Example:

1. Begin at the sink's required tier.
2. Follow incoming wires backwards.
3. When passing backwards through a transformer, convert the required output tier into the required input tier.
4. Continue until reaching one or more compatible generators.
5. Build candidate source-to-sink routes.
6. Score each candidate.
7. Select the lowest-cost route.

## Route Cost

Initial route scoring should include:

* Generator queue time
* Packet production time
* Wire travel time
* Transformer queue time
* Transformer processing time
* Current wire occupancy penalty

Approximate formula:

`route_cost = generator_queue + production_time + wire_travel + transformer_wait + transformer_processing + congestion_penalty`

The estimate does not need to perfectly predict future traffic.

## Route Commitment

Once assigned:

* Store the full route on the production job.
* Store the full route on the produced packet.
* Do not recalculate the route continuously.
* New demand requests may choose different routes based on updated congestion.
* Existing packets wait if blocked.
* Existing packets are destroyed only when their route becomes invalid.

---

# 13. Generator Production Queue

A generator production job should contain:

* Request ID
* Destination sink
* Output packet tier
* Assigned route
* Production duration

For MVP queue ordering:

* Use earliest deadline first.
* Use oldest request as a tie-breaker.

Starvation prevention may be implemented after the MVP.

A generator must count already reserved and queued production when estimating its availability.

---

# 14. Transformer Queue Estimates

Pathfinding should account for transformer congestion.

A simple estimate may use:

`transformer_wait = queued_jobs * conversion_time`

Include:

* Packets physically waiting.
* Reserved conversion jobs committed to existing routes.
* Current processing progress where practical.

Do not reserve physical wire positions in advance.

---

# 15. Congestion

Congestion is a central gameplay system.

Congestion may result from:

* Slow packets occupying wires.
* Shared trunks.
* Merge contention.
* Full transformer inputs.
* Full transformer outputs.
* Generator output blockage.
* Insufficient wire capacity.

Congestion should be visible.

When selecting a stopped packet or congested segment, highlight the first blocked object downstream where practical.

---

# 16. Progression and Rewards

Successfully delivered packets grant Grid XP or progression.

Progression is based on delivered power rather than elapsed time.

## Reward Checkpoints

Suggested structure:

* Regular checkpoint: minor reward.
* Every fifth checkpoint: major reward.
* Every tenth checkpoint: ultimate reward.

Exact checkpoint timing and formulas should remain configurable.

## Minor Rewards

Examples:

* Speed upgrade usable on a generator, transformer, or wire.
* Low-resistance wire.
* Additional wire capacity.
* Tunnel charges.
* Special power lines.
* Generator buffer upgrade.
* Transformer buffer upgrade.

Low-resistance wires should increase throughput, reduce spacing, or improve movement rather than duplicate every other speed upgrade.

Tunnel rewards should only appear on maps containing obstacles.

Special power lines may cross wires or obstacles without creating network connections.

## Major Rewards

Examples:

* Specialised generator.
* Transformer bundle.
* Significant generator upgrade.
* Additional production slot.
* Advanced wire infrastructure.
* Transformer capability upgrade.

Major upgrades should add strategic capability rather than only small numerical improvements.

## Ultimate Rewards

The primary MVP ultimate reward is:

* New general generator.

The new general generator:

* Produces any unlocked packet tier.
* Starts unupgraded.
* Acts as a second flexible production centre.
* Changes the structure of the player's network.

## Conditional Rewards

Reward options must be filtered by relevance.

Examples:

* Balanced transformer pair appears before step-up pair or step-down pair.
* Tunnel rewards appear only on obstacle maps.
* Generator upgrades require an eligible generator.
* Tier-specific rewards appear only when that tier is relevant.
* Rewards must not offer unusable infrastructure.

---

# 17. Level Structure

The MVP requires one complete playable level.

Suggested flow:

1. Begin with one general generator.
2. Spawn a small number of low-tier sinks.
3. Introduce new sinks over time.
4. Increase demand pressure gradually.
5. Introduce transformer use.
6. Offer progression rewards.
7. Reach a delivered-power completion target.
8. Allow endless continuation after completion.

Do not build many levels before confirming that the first level is enjoyable.

---

# 18. Win and Loss Conditions

## Win Condition

Complete the level after delivering a target amount of power.

After completion, the player may continue in endless mode.

## Loss Condition

The run ends when any sink's failure timer reaches zero.

This rule should be tested carefully because it may be too harsh.

Possible alternatives, if testing requires them:

* Strike system
* Global outage meter
* Brief emergency grace period

Do not add these alternatives unless testing shows the current rule is frustrating.

---

# 19. Required Player Feedback

The player must be able to understand:

* What packet tier each sink requires.
* Which generator is fulfilling a request.
* Which route is assigned.
* Which transformers are involved.
* What each transformer converts.
* What a generator is producing.
* Why a packet is stopped.
* Where congestion originates.
* How long remains before a sink fails.
* Why a proposed wire is invalid.
* Which wires would form a prohibited loop.

Required MVP feedback:

* Shape and colour packet icons.
* Direction arrows on wires.
* Sink powered and failure indicators.
* Generator queue display.
* Transformer conversion icons.
* Wire congestion visuals.
* Route highlighting when selecting a sink or packet.
* Loop highlighting during invalid placement.
* Clear blocked-output indicators.

---

# 20. Technical Architecture Principles

* Use Godot 4 typed GDScript.
* Keep simulation logic separate from visuals where practical.
* Avoid one large manager script controlling every system.
* Do not use physics simulation for packet movement unless required.
* Move packets along paths using deterministic progress values.
* Recalculate routes only when assigning or reassigning demand.
* Cache graph connectivity where practical.
* Pool packet objects if packet counts become large.
* Process dispatching at controlled intervals rather than every frame.
* Keep graph operations unit-testable.
* Use unique IDs for nodes, edges, packets, and requests.
* Avoid circular script dependencies.
* Avoid duplicated ownership of demand state.

Suggested systems:

* GridGraph
* PlacementController
* DemandDispatcher
* GeneratorComponent
* TransformerComponent
* SinkComponent
* PacketController
* JunctionController
* ProgressionManager
* LevelManager

---

# 21. MVP Implementation Order

Implement the project in this order:

1. Directed graph data model
2. Node and edge creation
3. Generator and sink connection restrictions
4. Directed cycle detection
5. Grid placement and loop highlighting
6. Automatic junction creation
7. Basic packet movement
8. Wire spacing and congestion
9. Branch and merge behaviour
10. Round-robin merge arbitration
11. Sink powered and failure timers
12. Demand request system
13. Central dispatcher
14. Source and route pathfinding
15. Generator production queues
16. Transformer conversion
17. Route invalidation and request reassignment
18. Progression meter
19. Minor rewards
20. Major transformer and generator rewards
21. Ultimate second general generator
22. One playable level
23. Endless continuation
24. Readability and debugging overlays

Do not implement progression before the core delivery loop works reliably.

---

# 22. Features Excluded From the MVP

Do not implement these unless explicitly added later:

* Bidirectional wires
* Allowed network loops
* Batteries
* Renewable generation
* Fuel systems
* Pollution
* Weather
* Maintenance
* Random wire failures
* Detailed electrical physics
* Smart programmable junctions
* Live rerouting of existing packets
* Large metaprogression systems
* Multiple complex levels
* Multiplayer
* Full economy or money system

---

# 23. Instructions for Cursor

Treat this document as the source of truth for the PowerGrid MVP.

Before modifying code:

1. Read this document completely.
2. Inspect the existing project.
3. Compare the current architecture against this specification.
4. Identify reusable systems.
5. Identify tightly coupled or incompatible systems.
6. Produce a migration plan.
7. Do not edit files until the architecture audit is complete.

When implementing:

* Work on one isolated system at a time.
* Do not rewrite the entire project in one step.
* Do not invent mechanics that conflict with this document.
* Ask for clarification only when a decision is not covered here.
* Prefer small, testable scripts.
* Explain which files will be created or changed before editing.
* Preserve working art, scenes, UI, and unrelated systems where possible.
* Replace broken simulation architecture rather than repeatedly patching it.
* Keep the old implementation available through Git or a legacy branch.
