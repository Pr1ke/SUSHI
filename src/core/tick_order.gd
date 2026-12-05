class_name TickOrder
extends RefCounted
## Named slots of the fixed tick order (TECH §3.3). A system returns one of these
## from [method SimSystem.order]; [SimWorld] keeps its systems sorted by slot.
##
## Slots are 100 apart, so a system that must run between two slots (for example
## StaffSystem right after JobSystem) can use [code]TickOrder.JOBS + 10[/code].
## Systems in the same slot run in ascending [method SimSystem.system_id] order
## (compared as Strings), which keeps the order stable.

## 1. Applies the queued commands ([CommandSystem]).
const COMMANDS: int = 100
## 2. Game time; emits hour, day and season events ([ClockSystem]).
const CLOCK: int = 200
## 3. Weather (M5).
const WEATHER: int = 300
## 4. Water networks: supply and demand, properties, satisfaction.
const WATER: int = 400
## 5. Tanks: conditions, growth, stress, feeding, health.
const LIVESTOCK: int = 500
## 6. Crops: moisture, fertility, growth.
const CROPS: int = 600
## 7. Machines: recipes, buffers, breakdowns.
const MACHINES: int = 700
## 8. Belts: item movement, transfers through ports.
const BELTS: int = 800
## 9. Logistics: requests and provides; creates haul and delivery jobs.
const LOGISTICS: int = 900
## 10. Jobs and staff: assignment, pathing, work progress, shifts.
const JOBS: int = 1000
## 11. Restaurant: customers, kitchen tickets, kaiten belt, service.
const RESTAURANT: int = 1100
## 12. Economy: wages, running costs, market prices, loans.
const ECONOMY: int = 1200
## 13. Reputation: reviews, star rating.
const REPUTATION: int = 1300
## 14. Rules: evaluates rule cards, queues commands for the next tick.
const RULES: int = 1400
## 15. Alerts: raises, merges and resolves alerts.
const ALERTS: int = 1500
## 16. Stats: rate counters.
const STATS: int = 1600
