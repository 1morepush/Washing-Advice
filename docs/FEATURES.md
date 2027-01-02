# Features

Full feature guide and screenshot gallery for **Washing Advice**. Back to the [overview](../README.md).

## In short

- **Photograph your clothes.** The app works out what each one is — type,
  fabric, colour, brand — and keeps it. Take the back too if there is a print
  on it. Adding a whole wardrobe? Photograph the pile first and submit the lot
  in one go, with no waiting between garments.
- **Scan the care label once.** Both sides if it has two, in whatever language
  it is printed in. Photograph it along with the garment and both are read in
  the same pass. Scan it again later and the second reading adds to the first
  rather than replacing it.
- **Say what is dirty.** Four piles — clean, to wash, washing, drying — and
  four ways to move a garment into the wash, including photographing the heap
  on the floor.
- **Get the loads to run.** Not "wash cold" but the programme, temperature and
  spin for *your* machine, with the reason for each choice.
- **Spilled something?** Say what it was and get a step-by-step treatment,
  checked against that garment before you see it.
- **Ask what to wear.** Outfits built from what you own, and — if you ask — a
  model's opinion on top, including which piece your wardrobe is missing.
  Optionally shaped by today's weather for a city you choose.
- **Say what you wore, in three taps.** At the front door, tired: tap what you
  had on and it is logged, and what needs a wash goes in the basket. An optional evening
  reminder opens that screen for you.
- **Open it on Today.** The weather, what to put on, and what the washing is up
  to, on one page.
- **Plan ahead.** An outfit on each day of the week with its weather, and what
  to wash in time for it. Start a load and the app says when it will be done.
- **In a shop? Ask whether to buy it.** Whether you own one like it, how many
  outfits it would make, and how fussy it is to wash.
- **Ask it anything.** "Can this go in the dryer?" answered against your own
  wardrobe, with a label reading kept apart from a guess.
- **Sell what you no longer wear.** Photograph it, or pick a garment you own,
  and get a Depop description ready to paste, a price worked out from what
  similar things sold for, and what Depop's fees leave you. Nothing is posted
  for you: Depop has no way to be told to.

## Screenshots

| Wardrobe | Laundry stages | Loads to run | Treat a spill |
|---|---|---|---|
| ![Wardrobe](../app/docs/screenshots/wardrobe-light.png) | ![Laundry stages](../app/docs/screenshots/laundry-piles.png) | ![Laundry plan](../app/docs/screenshots/laundry-plan.png) | ![Stain advice](../app/docs/screenshots/stain-advice.png) |

| Photograph every side | What the scan found | Collect the label | What the label changed |
|---|---|---|---|
| ![Collected angles](../app/docs/screenshots/scan-collected.png) | ![Scan review](../app/docs/screenshots/scan-review.png) | ![Collected label shots](../app/docs/screenshots/care-label-collected.png) | ![Care label review](../app/docs/screenshots/care-label-review.png) |

| Item detail | Tidy the cutout | Edit an item | Insights |
|---|---|---|---|
| ![Item detail](../app/docs/screenshots/item-detail-light.png) | ![Cutout editor](../app/docs/screenshots/cutout-editor.png) | ![Edit an item](../app/docs/screenshots/edit-item.png) | ![Insights](../app/docs/screenshots/insights-light.png) |

| Outfits | Saved outfits | Packing | Settings |
|---|---|---|---|
| ![Outfits](../app/docs/screenshots/outfits.png) | ![Saved outfits](../app/docs/screenshots/outfits-saved.png) | ![Packing](../app/docs/screenshots/packing.png) | ![Settings](../app/docs/screenshots/settings.png) |

| As a list | Wardrobe, dark | Item detail, dark | Insights, dark |
|---|---|---|---|
| ![List view](../app/docs/screenshots/wardrobe-list.png) | ![Wardrobe in dark mode](../app/docs/screenshots/wardrobe-dark.png) | ![Item detail in dark mode](../app/docs/screenshots/item-detail-dark.png) | ![Insights in dark mode](../app/docs/screenshots/insights-dark.png) |

| Sell | A listing | What you wore | One day of it |
|---|---|---|---|
| ![Sell](../app/docs/screenshots/sell.png) | ![Listing editor](../app/docs/screenshots/listing-editor.png) | ![Calendar](../app/docs/screenshots/calendar.png) | ![A day in the calendar](../app/docs/screenshots/calendar-day.png) |

| When the wash is done | Should I buy this? | Plan the week | Repairs |
|---|---|---|---|
| ![Wash timer](../app/docs/screenshots/wash-timer.png) | ![Should I buy this?](../app/docs/screenshots/should-i-buy.png) | ![Plan the week](../app/docs/screenshots/plan-the-week.png) | ![Repairs](../app/docs/screenshots/repairs.png) |

| Today | What you wore | Several at once | Your own colour and corners |
|---|---|---|---|
| ![Today](../app/docs/screenshots/today.png) | ![What you wore, and what needs a wash](../app/docs/screenshots/worn-today.png) | ![Editing several garments](../app/docs/screenshots/edit-several.png) | ![Appearance settings in purple](../app/docs/screenshots/your-own-look.png) |

| Year in review | Put away | Everything under More | Add a garment |
|---|---|---|---|
| ![Year in review](../app/docs/screenshots/year-in-review.png) | ![Putting away what is dry](../app/docs/screenshots/put-away.png) | ![More](../app/docs/screenshots/more.png) | ![Photograph a garment](../app/docs/screenshots/scan-capture.png) |

These are captures of the real app — a web build of `app/lib/main_demo.dart`,
which is the shipping code with storage, the camera and the backend
substituted. Not mock-ups. `app/tool/screenshots.mjs` drives them, so every
one of them is regenerated from the current build rather than being a picture
of how the app used to look. The clothes are openly licensed photographs
([credits](DEMO_PHOTO_CREDITS.md)), cut out by the app's own
background remover.

---

## What it's for

Most clothing is washed by guesswork. The label is unreadable, or it was cut
out, or it says "wash cold" without saying what that means on a machine whose
programmes are named *Cottons Eco*, *Mix 40* and *Sport*. So people either wash
everything on one middling cycle and slowly wreck the good things, or they sort
by colour and hope.

This app does three things about that.

1. **It remembers what your clothes are made of**, so "can these go in
   together?" has an answer rather than a guess.
2. **It reads care labels once** and keeps them, so a symbol you would have to
   look up becomes a decision you never have to make again.
3. **It translates care requirements into your machine's actual programmes**,
   because "40°C, gentle, low spin" is only useful if you know which dial
   position that is.

### The constraint everything is built around

Ruining a wool sweater is unrecoverable. There is no undo, and the failure is
silent until you pull a child-sized jumper out of the drum.

So **no laundry decision is ever made by a language model.** Every judgement —
what can share a load, at what temperature, on which cycle, and why — is made by
deterministic, offline, exhaustively tested code in `packages/wardrobe_core`.
The AI layer is confined to *perception*: turning pixels into facts. The UI is
confined to *presentation*.

The corollary is that **the app is honest about what it does not know.** A
fabric guessed from a photograph is labelled as a guess, the care derived from
it is labelled as a guess, and the app asks you to scan the label. A fact read
off the manufacturer's own tag is labelled as such and acted on without asking.
Those two look different on screen, because acting on the wrong one shrinks a
jumper.

---

## What it can do

### Build a wardrobe from photographs

Photograph a garment and the app identifies its type, colour, fabric, brand,
pattern and cut, each with a confidence and a stated source. It suggests a name.
Anything it is unsure about is flagged for you to confirm rather than silently
accepted.

**Take as many photographs as the garment needs.** A capture collects rather
than identifying, so you can turn the shirt around before anything is decided —
a plain navy tee and one with a large print across the back are identical from
the front, to you and to the app. Each shot carries what it shows: front, back,
a detail, a logo, a brand tag, guessed by the order you take them and
changeable with a tap. They go up together as one garment, and a print on the
back reaches the name and the description, which is what lets you pick that
shirt out of a drawer of similar ones.

**Adding a whole wardrobe at once.** Photographing forty garments through a
flow that stops to think after each one means forty round trips you have to
stand through. *Several garments* inverts it: photograph one, tap **Next
garment**, carry on through the pile with nothing sent, then submit the lot and
put the phone down. It reports "9 of 40" rather than spinning, and one garment
failing never costs the batch — anything that could not be read is counted at
the top of the review, above the Save button, and shown *with the photograph
you took of it*, because a pile of forty is not something you can search by
number. Same for a care label that did not come out: the garment is saved
either way, and the tag that needs photographing again is shown. You still see
everything before it is saved, but once for the whole batch rather than once
per garment.

**One photo per garment** turns that into shoot, shoot, shoot: every photograph
finishes its garment, so there is no tap between them. And photos can be
imported straight from the camera roll, one garment each — a phone's own camera
is faster than any in-app one, so the quickest route is to photograph everything
with it and hand the lot over in a single tap. Both skip the back and the care
label, which is the trade: documenting a wardrobe is a different job from adding
a shirt properly.

**Faster still: lay a few out.** *A few at once* takes one photograph of several
garments spread on a bed and gives you a garment for each, with its own picture
cut out of the shot by the box the detector drew around it. An armful at a time
rather than a garment at a time. It needed no new model work — the pile scanner
has read several garments from one photograph since the laundry planner shipped;
it had just never been pointed at the wardrobe. Anything it finds that you
already own is shown and left unticked, so photographing a drawer you half-did
last week does not give you two of everything.

**Or add clothes from a photo of you.** *From a photo of me* takes ordinary photos
of you wearing outfits (pick several from your library, or take one) and gives
you a tile for each garment and accessory it can see: a top, trousers, shoes, a
hat. Each is named, typed and cut out of your real photo, so the picture is your
clothes rather than a redrawn product shot, and it costs no more than the free
scan. Photos are read one at a time with "Photo 2 of 5" shown, and a busy server
is waited for rather than failing the batch. Garments you already own, or that
came up in an earlier photo of the same batch, are shown and left unticked. The
photo is kept once as each garment's **Worn** photo. Each garment keeps an
untouched crop of the photo around it, and the cutout is laid over that crop, so
the cutout editor's "add back" brush can restore anything the outline missed.

Be clear about what that gives you. The pictures are your clothes *as worn*, with
creases and your shape, not catalogue photos. A shirt under a jacket or trousers
under a long coat come out partial. How clean the outline is depends on the
model: where it returns only a box, the tile is a plain crop with the background
still in it, and says so ("Includes some background"); on the garment's page you
can mark it out by hand or take a new photo ("Clean up" is made for clothes laid
flat and may not cope with a photo of a person). Thin things like glasses and chains are the likeliest to come out
rough. A photo cannot show a care label, so these garments get the usual "scan
the care label" prompt. Each photo is one request against the free allowance,
which is metered by the minute, so a big batch is worked through slowly.

Where one garment ends and the next begins is your tap rather than a guess.
Merging two loses a garment outright and splitting one puts a phantom in the
wardrobe, and the tap costs less than either mistake.

Every item's background is removed, so the wardrobe is a wall of garments
floating on the page — browsable by shape and colour before you read a word,
the way you would look along an actual rail. That is not decoration: a grid of
photographs taken on assorted beds and carpets is a patchwork of backgrounds
with clothes somewhere inside it.

A list view is one tap away for when you are comparing rather than hunting, and
it shows the full fabric composition that a grid cell has no room for.

Anything added before the feature existed, or whose background defeated the
remover on the day, can have a cutout made from the photograph already stored —
without re-photographing the garment.

**Cutouts are made on the phone.** In the web app the same small model the
server runs (`u2netp`) runs in the browser, through ONNX Runtime Web: about two
seconds a garment, no waiting for a sleeping server, no rate limit, and the
photograph is not sent anywhere to be cut out. The first cutout downloads the
runtime and the model, about 19 MB, once; the browser keeps them after that.
When it cannot be done on the phone (an old browser, no network for that first
download, or a photograph the model cannot separate) the server is asked, as
before. On-device and server cutouts are the same pipeline, step for step, and
match to within a pixel or two on the outline.

**The board is taken off too.** A white board that does not fill the photograph
used to come back as part of the garment, or leave a white wedge between two
trouser legs. The model is now asked a second time about only what it found, and
a patch in the background's colour, as flat as a board and closed in by garment,
is dropped. Cloth has folds and a board does not, which is how a white sleeve or
collar on a white board is kept. Every garment is then shown on the same grey,
light enough for black and dark enough for white.

When the remover improves, **Redo cutouts** (offered on the Wardrobe while it
still shows cutouts from before 0.48.1, and always in Settings) re-cuts the whole
wardrobe from the stored originals, one garment at a time, with progress and a
Cancel. It replaces a cutout only when the new one is plausible, carries on past
a failure, waits out the server's rate limit when it has to use the server,
skips garments photographed worn,
and **never touches a cutout you edited by hand**; **Cut out again** on a
garment's page does replace one, after asking.

When the remover gets it wrong, you fix it with a finger rather than arguing
with it. **Remove** rubs out what it left behind; **Restore** paints back what
it ate, and paints back the photograph's own pixels rather than a colour, so a
repaired edge carries the garment's real colour.

Then **Let the app finish the edges** hands your rough work back to the
remover. That is not a retry — the remover is deterministic and the same
photograph gives the same wrong answer. It is a second attempt at a *different
picture*: once the bedding and the other clothes are painted away, what it is
given is a garment on an empty field, which is the easy case. Three rules keep
it from making things worse:

- It is sent on an **opaque ground chosen against the garment**, white behind a
  dark one and near-black behind a pale one. Sent with transparency the remover
  flattens it onto black, and a black t-shirt then becomes the same colour as
  the background it is meant to be separated from.
- It may only **subtract**. Its answer is intersected with what is already on
  the canvas, so it can take more away and can never put back what you removed
  by hand — you can see the garment and it cannot.
- A pass that would keep **less than half** of what was visible is refused with
  its reason, because that is a failed segmentation rather than a tidier edge.
  Your own tidying is left exactly as it was.

And when the photograph itself was the problem — the garment held against a
wall its own colour, with a hand and a shadow in shot — no mask rescues it.
**New photo** takes another and asks what the garment is a second time. The
review shows only what the new answer *changes*, and anything you set by hand
survives it: a corrected brand is not reverted because you retook the picture.
The old photograph is kept, in case the second attempt is worse.

### Read care labels

Scan the tag and the app reads the ISO 3758 symbols. The review screen shows
**what the label changed** rather than what it says — because you already have
care instructions, and the useful information is where the manufacturer
disagreed with the rule the app had been applying.

That is how you find out a particular wool jumper is superwash and can go in the
machine at 40°, which is not something you learn by reading a label once and
forgetting it.

**Photograph the label with the garment.** Mark a shot *Care label* while you
are adding a garment and it is read in the same pass — no saving the garment,
reopening it, and starting a second scanner for a tag sewn into the thing you
were still holding. What the manufacturer says then displaces what the fabric
suggested, and the review screen tells you which of the two you are looking at.
A label that comes out blurred does not cost you the garment: it is identified
and saved as usual, and the screen says the label could not be read rather than
letting you assume the real instructions are in hand.

**Labels with more than one side.** Tags are routinely printed on both faces, or
continue onto a second tag sewn behind the first. Photograph each one and they
are read together as a single label. Nothing is read until you say so, so you
can turn the tag over first, and a blurred shot can be dropped without starting
again. Where two photographs contradict each other the lower, safer figure wins
and the disagreement is counted as unreadable — there is no way to tell from a
photograph which of the two was misread.

**Labels in another language.** The symbols are ISO 3758 and mean the same in
every country, so a foreign label is already almost entirely readable — only the
words needed work. `kalt`, `froid`, `frío` and `冷水` all reach the same 30°C;
`laver séparément` and `separat waschen` both reach "wash separately". The app
says which language it read, and shows the wording **exactly as printed** rather
than translating it back at you, because that is what you check the app against
with the tag in your hand.

**Scanning again adds to what you had.** A second reading no longer replaces the
first: what the new photograph shows wins, what it does not show is kept, and
warnings from both accumulate. So photographing the back of a tag weeks later
does not lose the wash symbols off the front. The review names the fields it
carried over rather than read, and offers to use only the new scan if the old
one had it wrong — a merged label is only as trusted as the weaker of its two
halves.

### Get a stain out

Pick a garment, say what was spilled on it, and get an ordered treatment with
the reason for each step. Add a photograph if you are not sure what the mark
is; what you tell it still comes first.

**The advice is checked against that garment before you see it.** The model
proposes a treatment for the substance; `StainSafety` in the core vets every
step against this garment's real care and removes what it forbids, saying which
instruction it broke. A wool jumper is never told to take a chlorine soak —
chlorine hydrolyses protein fibres, so that one holds even when a label says
bleaching is fine, because the label is then wrong. What was left out is shown
rather than silently dropped: "the usual next step is a chlorine soak, and this
garment cannot take it" is genuinely useful, and it is the only way you learn
why your treatment is shorter than the one on the internet.

When nothing is safe to try at home, it says so instead of inventing something
gentler that will not work.

The steps **appear as they are written** rather than after the whole answer is
ready — they come in the order you carry them out, so the first one is readable
while the rest are still arriving, and each is vetted as it lands rather than in
a batch at the end. If the connection drops halfway it says so, instead of
showing you half a treatment as though it were the whole thing.

Finishing one records it in the garment's history and puts it in the wash, and
the load it lands in carries a warning to check that mark before anything goes
near heat — drying sets whatever did not come out.

### Say what you wore, at the front door

The information only exists for about a minute — you are taking clothes off at
the end of a working day and the next thing that happens is they land in a pile.
Anything that costs more than a few seconds at that moment does not get done,
and a wardrobe that quietly stops matching your wardrobe is worse than no
record at all.

**What did you wear today?** sits at the top of the basket. Tap the garments;
they are logged as worn, and what needs a wash goes in the basket. No photograph —
they are already in your wardrobe, so this is recognition rather than capture.

**Only what is due goes in the basket.** A tee goes after one wear, trousers
after four, jeans after six, and shoes and belts never. Each garment you pick
says which it is ("Blue jeans · wear 2 of 6") and a tap changes it. The number is
on the garment's page, where you can set your own. The usual numbers are
`usualWearsBeforeWash` in the core, and every "I wore this" in the app goes
through the same `WearLog`, which also counts one garment once a day however
often it is tapped.

**Missed a day?** Choose **Yesterday** or **Earlier** at the top, or open the
empty day in the calendar. Clothes that have reached the wash since are offered
too, and stay where they are.

**From a photo.** Instead of tapping, take or pick one mirror photo. The app
finds each garment, matches it against your wardrobe, and shows "You're wearing:
Blue jumper, Black jeans" ticked for you to confirm before anything is logged.
A match it is not sure of is shown *unticked* and is never recorded silently,
because a wear against the wrong garment skews its wash count and cost per wear.
What matches nothing is listed apart as "Not in your wardrobe — add it?", which
hands that garment to the add flow above, already selected. It is the same scan
and the same free request, with the same limits: clothes shown as worn, partial
when layered.

The design is almost entirely in the ordering, because the failure mode is
scrolling. Recently worn, due a wash (`wearsSinceWash` is the domain's own
answer to that), and most worn put the likely answers on the first screen. Then
tapping one reorders the rest around it: the co-wear graph, derived from the
event log, brings up what you usually wear *with* it, and says so on the tile —
a list that rearranges itself for no visible reason is worse than one that does
not rearrange at all.

The screen is only half of it, because an app that has to be remembered in
that minute is not opened. **Settings → Reminders** schedules a
notification at a time you choose — half past eight by default — that asks the
question; its tap opens the three-tap screen directly, whether the app was
running or closed. The phone runs the schedule rather than the app, so it
keeps coming on evenings the app is never opened. Phone builds only: no
browser can schedule a notification for later, and the web version says so.

### Keep track of what is dirty

Every garment sits in one of four piles — **clean**, **in the basket**,
**washing**, **drying** — and the Laundry tab shows the last three as **Basket,
Washing, Drying** (the clean pile is the Wardrobe, one tap along the bottom bar)
and moves things between them. The basket is not a list: it is run through the
same sorting engine as a pile scan, so it shows the loads to run, the programme
and temperature for each, and why. **Photograph a pile** is at the top of the
Basket, where the washing is.

Garments are shown by their pictures, and a picture is something to look at:
tap one in a load, in a stage list or at the top of its page and it opens full
screen, as photographed rather than as cut out. Pinch or double-tap to zoom,
swipe for its other photos, pull it up or down to put it away, and **Open
garment** takes you to its page. Where a
tap already does something (an outfit's pieces open the garment, *What did you
wear today?* picks it) a long-press enlarges instead.

Four ways in, because the moment you notice something is dirty varies:

- from the garment's own page, one tap;
- **long press** anything in the wardrobe to start picking, tap the rest, and
  send the lot at once — a full basket one garment at a time was never going to
  happen;
- a checkbox when reporting wear, off unless you tick it, since plenty of wear
  is spotted on a hanger and has nothing to do with washing;
- straight from a pile photograph, for the garments it recognised.

And a way back out of each, because things land in the basket by mistake and
jumpers come out of the dryer still damp.

Starting a load moves it into the machine **and records the wash** in the same
action — that record is what "times washed" and every later fading and
shrinkage judgement rest on. Which is also why you cannot drop a garment into
the drum by hand: a move with no record would quietly corrupt the history the
rest of the app reasons from.

### Sort a pile of laundry

Photograph the heap. The app finds each garment, recognises the ones already in
your wardrobe, and groups them into loads with the programme, temperature and
spin to select.

Recognition is the point. A garment lying twisted in a pile is a poor subject;
the same garment photographed properly once, with its care label read, is a
good one. The pile scan only has to work out *which* item it is looking at —
after that it uses what the wardrobe already knows, not what a crumpled sleeve
suggests.

**It refuses to sort what it is guessing at.** A garment it has never seen
before gets a fabric estimated from one photo, and the app will not build a
load on that — it says which items need identifying first. That is the same
rule as everywhere else, applied at the last possible step: the cost of being
wrong is a ruined jumper, and there is no undo.

The middle case is asked about. When a garment in the heap *might* be one you
own — three near-identical black tees, or a hoodie photographed badly — the
plan puts the question with the likeliest matches as buttons: "Is this your
navy Nike hoodie?" One tap brings that garment's real care label into the
plan; "None of these" leaves it as new. Acting on a maybe without asking is
how one garment's label ends up on a different garment, so it never does.

### Explain itself

Every recommendation carries its reasoning:

```
LOAD 4: Darks (delicates) — cold, hand wash
  • Wool sweater                 70% Wool, 30% Acrylic

  WASH
    Programme:   Hand Wash/Wool
    Temperature: 30°C
    Spin:        600 rpm
    Extra rinse  ON
    i Fill the drum to no more than 40% on this programme —
      gentle cycles cannot move a full drum.
  DRY
    Do not tumble dry
    ⚠ Do not tumble dry this load. Dry flat to keep its shape.
  WHY
    · Running at 30°C because Wool sweater must not be washed hotter.
    · Using a delicate cycle because Wool sweater needs gentle handling.
    · Spin capped at 600 rpm to protect delicate fabrics.
    · Air dry this load: Wool sweater must not be tumble dried.
```

### Notice that clothes age

A care label describes a new garment. Report that something is pilling, fading
or has a loose seam and the app washes it cooler and gentler than the label
says, stops tumble drying it, and drops it a fabric class so it sorts into a
gentler load.

The sheet says what the report will do *before* you make it, and says when it
will do nothing — a broken zip is a repair, not a laundry decision, and slight
fading is worth recording without changing a cycle.

**Or photograph it.** *Check for wear* on any garment reads the places things
actually go — cuffs, elbows, underarms, the seat — and says what it can see.
Nothing is recorded until you agree: each finding is a separate question with
its own yes and no, it tells you where to look so you can check it against the
garment in your hand, and it says when accepting one would change how the thing
is washed. "Nothing to report" is the usual answer and it says so plainly; a
finding it was not sure enough about is dropped, and it tells you that rather
than pretending it saw nothing. Reporting by hand still works — this is the
quick way, not the replacement.

### Correct it

Anything the camera got wrong can be fixed, and a correction outranks every
other source permanently. Changing the fabric re-derives the washing
instructions immediately — a form that let you correct 100% wool to 100% acrylic
while still recommending a wool cycle would be worse than no form at all.

Colour is worth correcting more often than it sounds. A camera reads navy as
black under warm indoor light more often than it should, and the colour decides
which load the garment goes in — so you can set it by hand from named swatches
or a hex code. Name more than one and the first is the one it mostly is, which
is what keeps a white tee with a navy print out of the whites.

A garment whose colour was never recorded says so where it matters: the colour
row offers to set it, and the laundry section admits that "darks" was an
assumption rather than a look at the garment. It lands in darks because that is
the harmless mistake, not because anything examined it.

### Take back a tap

Everything that moves a garment or logs a wear or a wash offers **Undo** for a
few seconds, and Worn today offers it on its last page. The garment goes back
where it was, and the wear or wash stops counting everywhere: the counters,
cost per wear, the calendar and what the app thinks goes together.

The history is append-only, so nothing is erased. An undo is a move that names
the events it takes back (`LifecycleChanged.retracts`), and whatever counts or
shows history reads through `withoutRetracted`. It is carried on a move, not an
event of its own, so an earlier version opened on the same data can still read
it. Sync and backups keep the whole record.

### Keep a history

Mark a load washed and every garment in it gets an event recorded — with the
programme, temperature and spin actually used, and the machine's name so the
record stays readable after you replace it. Mark an item worn and the same
happens.

That history is the source of truth; the counters on each item are a cache of
it, rebuildable by replay. It is also what makes several things work that
cannot without it: cost per wear has a divisor, "never worn" means something,
and a new red shirt stops being isolated into its own load once it has been
through the machine three times and stopped bleeding.

### See what you wore, day by day

**More → Calendar** is a month at a time, built from the same wear history. Each
day with something logged shows small pictures of what was worn (three, and a
"+2" for the rest); today is marked, and days with nothing are left quiet. A
line above the grid says how many days were logged that month and which piece
was worn on the most of them. You can page back to the month of the first wear
and forward to this one, not into the future.

Tap a day to see its pieces large. Each opens its garment. **Wore this again
today** records them the way "Wearing this" does on an outfit idea (the wear,
and into the basket), and **Save as an outfit** names them and keeps them with
the others. Days are the *local* day: a wear logged at 23:30 is that evening
and not the next morning in UTC. A garment deleted since keeps its day and is
shown as no longer in the wardrobe. A wardrobe with no wears yet says how wear
gets recorded.

### Look back over a year

**More → Year in review** says what you wore most, what has cost least per wear,
the color you wore most, your busiest month, and what you did not wear once. A
garment you have since sold still counts. **Make a picture to share** draws it
as one 1080×1350 card on the phone; nothing is uploaded.

### Search and filter

By category, colour, fabric, brand, season, favourites, never-worn, or items
still waiting for a label scan — plus free text and six sort orders, including
cost per wear.

**Save** in the filter sheet keeps a search under a name, as a button at the top
of the Wardrobe. **Clean now** shows only what is not in the wash. Saved filters
are in a backup.

### Change several at once

Hold a garment in the Wardrobe, tap the others, then **Edit**: set the season,
the brand or how often they are washed, add them to favorites, pack them away or
delete them. Everything but deleting can be undone.

### See today in one place

**Today**, on the bottom bar, has the weather, what to put on (your plan for the
day if there is one, an idea if not), the wash that is running, what is on the
line and when it should be dry, and tomorrow. Once you have said what you are
wearing it shows that instead. It works nothing out for itself: each card is the
screen it came from. Settings → Layout can open the app on it.

### Suggest something to wear

Pick an occasion and get outfits built from what you own and is not currently in
the wash. Every suggestion says why it was made — "opposite colours, which set
each other off", "you have not worn this in 130 days" — because a suggestion
with no explanation is either obeyed blindly or ignored.

Colour is judged in CIELAB hue, which is the opponent space human vision
actually uses rather than the wheel taught in art classes. That means red comes
out opposite cyan, not green, and red with green is scored as the difficult
pairing it is. The thresholds were set from measured garment swatches after the
wheel-derived ones proved wrong, and the tests pin them against named colours.

Pattern and texture count too, as rules rather than a model's taste: a stripe
with a check, two loud prints, or sportswear with tailoring marks an outfit
down, and the card says which pieces may compete. Matching pieces are recognised
as a set. A garment whose pattern was never recorded is not judged on it.

Suggestions are also deliberately made *different from each other*: ranking by
score alone produced five variations on one outfit, which is one suggestion
shown five times.

**Save** one you like and it is kept under a name, with a count of how often
you actually wear it — the one number a per-garment history cannot produce,
since the log knows the tee and the jeans were worn on the same day but not
that they were worn together *as that outfit*. Saving and wearing are separate
acts, because "keep this" is not "I am wearing it today".

Tap **Wearing this** and every item in the outfit is logged at the same
instant, which the app reads back as one occasion, and what is due a wash goes
in the basket, the same as saying what you wore at the front door. Pairings that recur become
`wornWith` links, and those links feed the next round of suggestions — so the
app gets better at your wardrobe by being used. The links are *derived* from
the event log rather than stored, which means no second source of truth to keep
in step and no cold start for anyone who has already been logging wears.

What it was *for* is learned the same way. **Worn today** offers an optional
"What was it for?", and a garment worn for an occasion on two separate days is
offered for it from then on, whatever the default table says about its type.
Undo takes the lesson back with the wear.

The inference is deliberately narrow, because a wrong link is worse than a
missing one: a pair must recur before it counts at all, and the strength is a
conditional rate — "when you wear the blazer, you wear those trousers" — shrunk
toward zero when there is little evidence, so two observations out of two does
not claim the same certainty as twenty out of twenty.

### When to wash

With a city set for the weather, the top of **Laundry → Basket** has a **When to
wash** card: the best day this week to dry washing outside and why ("Saturday is
the best day to dry outside: dry, mild, a breeze, up to 16°"), and the week as a
row of days marked good, fair or indoors. The forecast is the same free
Open-Meteo one, asked for seven days. The rule is `dryingOutlook` in the core,
with every threshold named: rain likely at 40% chance or 1 mm, too cold below a
5° feels-like high, too windy above 45 km/h; good when it is dry (under 20%),
mild (14° or more) and breezy (8 km/h or more); fair otherwise. The earliest of
the best days wins, since the nearer forecast is the surer one. Care labels
still rule: the card says so, because some things should not dry in the sun.

You are also told **before the drawer is empty**: *Down to 2 clean T-shirts*, or
that there is enough for a full load. It counts only what is washed after every
wear and owned in fours or more, leaves out what is already on the line, and
**Not now** puts one away for two days. It is on Today and the Wardrobe when you
open the app; a closed web app cannot send a reminder. The rules are `washNudges`
in the core.

### When the wash is done

Starting a load starts a timer: *Ready about 6:40 PM*. The length is a guess from
the programme, and can be moved by five minutes at a time. When it is done, the
app says so wherever you are in it, and offers to open the pile. The installed
iPhone and Android app can also remind you while it is closed. A web app cannot
without a push server, and says as much. A running wash is on one device only.

### When it will be dry

**Put away** lists what is on the line by where it lives, with a tick beside each,
so one button puts the lot back and anything still damp stays.

The top of **Laundry → Drying** has a **Dry by** card: when what is hanging up
should be dry on the line outside (only with the day's forecast, and not on a
day for drying indoors), on a rack indoors and in the dryer (only what the
labels allow), each naming the garment that takes longest. Each garment counts
from when it moved to Drying. The hours are `dryingHours` in the core, rough by
design: two for synthetics and silk, three for linen, four for everyday cotton,
six for denim, hoodies, coats, towels and wool, eight for down; half as long again on a
fair day and two and a half times indoors; an hour in the dryer, an hour and a
half for heavy things. If the line would still be out after six, it says to
bring it in and finish indoors.

### Dress for the weather

Outfits → Ideas can take today's weather into account, for free. Choose a city
in **Settings → Weather** (type it, pick it from the matches; no device location
is used) and the top of the tab shows one line — "London · 9–14°, feels 7° · rain
likely this afternoon" — and the ideas are reordered by what the day asks for.
Celsius or Fahrenheit (the default follows the phone's locale; US is °F), a
switch turns it all off, and **Ignore the weather**, beside the season, shows the
plain ideas without leaving the tab. Pull down, or tap the refresh arrow, to
re-read it.

The rule is small and every step is visible, in `wardrobe_core`
(`outfits/weather.dart`, `weather_fit.dart`). From the day's *feels-like*
temperatures, weighted towards the warm half of the day (`0.4 × low + 0.6 ×
high`), it picks a band: freezing below 0°C, cold below 8°, cool below 15°, mild
below 21°, warm below 27°, hot from 27°. Rain is "likely" at 50% chance or 1 mm,
"possible" from 30%; wind counts from 30 km/h. A jacket or coat is wanted when
it is cool or colder, when rain is likely or it is snowing, when it is windy and
not warm, or when the morning starts below 10°. The builder then nudges its
scoring: long sleeves and heavy knits up in the cold, shorts and sandals out;
short sleeves up and heavy knits and coats down in the heat; a waterproof layer
and boots up in the rain, sandals and suede down. Pieces that are plainly wrong
for the day are dropped when the wardrobe has something better, and kept when it
does not, so a small wardrobe still gets an idea — plus a line saying what is
missing ("No waterproof layer in your wardrobe"). Each idea carries its reason
("Cold and rainy: a waterproof jacket and closed shoes"), said once above the
list when it is true of all of them.

What leaves the phone: the text you type into the city search, and the
coordinates of the city you pick, which go to
[Open-Meteo](https://open-meteo.com/) (free, no key, no account) straight from
the app. Nothing about the wardrobe is sent, and the server in this repository
is not involved. The forecast is kept for an hour in memory, and the last good
one in preferences, so opening the tab does not refetch every time; if the
weather cannot be had, the line says so quietly and the ideas work as before.

Limits, stated plainly: it is a forecast, not a promise. The rules are simple
and the thresholds are a judgement, not a measurement. It only uses what the
wardrobe records — an item's type, its sleeve length (or the sleeve its type
implies), its fibre, and its tags — so it cannot know a jacket is waterproof
unless it is tagged `waterproof`, or a shoe is suede unless it is tagged
`suede`; where it cannot tell it makes no judgement rather than guessing. It
plans for one day, not a trip, and the Stylist (a model) does not see the
weather.

### Ask a model what goes with what

The suggestions above are arithmetic the app can defend line by line. They also
know only that stripes and checks tend to fight, not whether *this* fine stripe
and *that* loose check do, and have no opinion on proportion or formality.

The **Stylist** section of **Outfits → Ideas** is where that judgement is delegated — the one place in the
app a model's *opinion* is welcome, because nothing here can ruin a garment. A
bad outfit is a bad day. It reads what your wardrobe is made of, not your
photographs, and gives its reasoning in its own words so you can disagree with
it. Under the same occasion filter as the built suggestions but in a section of
its own, and every card is labelled — "From your wardrobe" or "Stylist idea" —
because taste and arithmetic are different things and you are entitled to know
which you are reading.

What is *not* delegated is the facts. Every proposal is resolved against the
real wardrobe first: an id it made up, a garment in the wash, two tops at once,
or anything that does not add up to something wearable is refused before you
see it, and the section says how many were set aside and why.

**What you are missing.** Tick a box and it also names pieces you do not own
that would go with the ones you do — the dark blue jeans a light graphic tee has
been asking for. Each says which of your clothes it goes with, by name. A
suggestion anchored to nothing is dropped, because that is a shopping list
rather than advice, and so is anything already hanging in your wardrobe. No
brands, shops, prices or links: it describes the garment and stops there. Off
unless you ask — plenty of people keep a wardrobe app precisely to buy less.

### Six identical socks are one row

Copies collapse into a single row, because six of them crowd out the garment you
were actually looking for. Tap to open the group, tap again for one of them.

The count still says six, because six is what you own, and picking a group picks
every copy — a bulk move that took one sock and left five in the drawer is the
worst thing this could do. Copies are recognised from facts that were actually
established, so two garments with nothing recorded about them are *not* thereby
the same garment. It is a display decision and nothing else, and it can be
turned off.

### Pack for a trip

Say how long, what kind of days, and whether there is a machine where you are
staying. The quantities are ordinary packing arithmetic — a top a day, a bottom
every three, underwear plus a spare — capped by the wash interval when laundry
is available, which is the difference between a carry-on and a hold bag.

The part a packing app cannot do is the note underneath:

> *2 packed items need hand washing or professional care, which is awkward away
> from home*
>
> *Washing this lot properly means 3 separate loads (whites, darks, brights).
> Dropping one colour would make it fewer.*

And when the wardrobe cannot supply what the trip needs, it says so rather than
handing over a short list that looks complete.

### Plan the week

**More → Plan the week** lays out today and the six days after it, each with its
forecast. A day takes an outfit from up to three ideas dressed for that day's
weather, from your saved outfits, or piece by piece. A shirt already planned for
another day is not suggested twice; jeans and shoes may be.

Anything in the way is said on the day: *Wash the navy shirt by Wednesday*, or
that it is still in the wash, packed away, waiting to be mended, or planned
earlier in the week and dirty by then. **I wore this** on today's outfit records
it. The plan stays on the device and is in its backup; it is not synced. The
rules are `planWarnings` in the core.

### Swap the seasons

**More → Seasonal swap** packs away what the season does not need and brings
back what it does, in one go, with a tick beside every garment so one jumper
can stay out. Which way starts from the week's forecast (an average feels-like
high under 12° is colder, 18° or more is warmer) or else the time of year, and
can be switched. A garment moves by the seasons recorded on it; with none,
only the obvious ones do (shorts, sandals, vests and swimwear; coats, jumpers,
scarves, gloves and boots), so jeans and tees stay put. Packed-away clothes
leave the everyday Wardrobe, its counts and the outfit ideas, and wait under a
**Packed away** chip on the Wardrobe; one garment can be packed or brought back
from its page. When the weather turns and the swap would move something, the
Wardrobe offers it; **Not now** puts that away for two weeks.

### Make a picture of an outfit

Every outfit idea is shown laid out flat. The share arrow on it, or **Make a
picture** on a saved outfit, turns that into a picture: it lays the
garments out flat (top above bottoms, shoes below, a jacket beside, small
things down the side) on a plain light ground, using the cutouts, and saves it
to Photos or sends it from the share sheet. A garment with no picture is drawn
as a tile of its colour with its name. It is drawn on the phone at 1080×1350;
nothing is uploaded. The arrangement is `flatLay` in the core.

### Ask whether to buy it

**More → Should I buy this?** takes a photograph, a screenshot or a shop's link,
and answers from your own wardrobe: whether you have one like it, how many
outfits it would make with what you own, and how fussy it is to wash. Correct
the type or color and the answer follows. Nothing is saved unless you press **I
bought it**.

A link is read by the server through the same web search service as prices, so it
needs `TAVILY_API_KEY` ([below](FEATURES.md#turning-on-live-prices)). Without it, or when a
shop refuses, the app goes by the words in the link and says so.

### Mend it

**More → Repairs** lists each garment with a reported fault a needle, a comb or
some glue can deal with, what you need and the steps. It says when to mend
before the next wash, and to ask a tailor first when the damage is severe.
**Mended** takes the fault off the record, and brings back a garment that was
set aside once nothing else is wrong with it.

### Know your exact machine, not just its brand

**Settings → Washing and drying** lets you pick from nine seeded brand
archetypes — a plausible programme line-up for that manufacturer's machines in
general, labelled `isVerifiedModel: false` from the start. Or type your
machine's exact brand and model and AI builds its real programme list from its
own knowledge of that specific appliance, once, when you set it up — not on
every scan. If it has no reliable knowledge of that exact machine it says so
rather than inventing programmes, the same honesty rule as everywhere else in
this app. Either way, the result runs through the identical matcher that turns
"40°C, gentle, low spin" into whatever your dial actually calls it.

### Sync between your own devices

Optional, and off until you turn it on — the app is offline-first and stays
fully usable without it. What it carries is the wardrobe, its history and its
photos; saved outfits and the listings on the Sell tab stay on the device they
were made on.

A second device joins by scanning a square, pasting a code or typing a key, and is
told which server it is about to join first. After that the devices sync when the
app opens, when you come back to it and shortly after a change. [Syncing your
devices](SYNC.md) has the steps.

Reconciliation happens **on the device**, not on the server. Items merge by
provenance, so a scanned care label beats a photo guess whichever arrived
later. Events merge by union, because two phones that each recorded a wash have
each recorded a real wash. Counters are then rebuilt by replaying the combined
log rather than being merged, which is why events are pulled before items are
reconciled.

The server is deliberately a relay that knows nothing about garments. Putting
the merge rules there too would mean maintaining the same subtle logic in two
languages, and the copy that matters is the one that has to work on a train.

Deleting a garment syncs too. The row stays behind as a hidden marker — a
tombstone — because a row that is simply gone cannot be told to anyone, and
without one the garment came back from whichever phone still had it. A
deletion wins the merge outright: a wear logged on the tablet that afternoon
does not resurrect what the phone deleted that morning.

Two details of the bookkeeping are worth knowing because both were bugs once.
The bookmark a device keeps is the server's clock *at the pull*, not the time
its own push was accepted — between the two, another device may have pushed,
and a bookmark set at the acceptance skipped those changes for good. And
changes go up in batches of a few hundred records, so the first sync of a
wardrobe that has been in use for a while does not fail on the server's
per-request limit every time it tries.

There is a suite that starts the real server and drives two independent devices
against it, because that is the only place a cross-language wire break shows up
— both halves pass their own unit tests happily while a renamed field silently
drops data between them. It found two such bugs the first time it ran.

### Getting around

A bar along the bottom holds the five places you move between all day:
**Wardrobe**, **Today**, **Laundry**, **Outfits** and **More**, which holds
**Sell**, **Ask**, **Should I buy this?**, **Plan the week**, **Packing**,
**Calendar**, **Repairs**, **Year in review**, **Insights** and **Settings**.
There are six places and room for five, so one is always under More: Sell, unless
you swap it in under Settings → Layout. Ask had a place on the bar once, and an
old link to it
still opens it. Each place keeps its own history. Go
three screens deep in the wardrobe, switch to Laundry and back, and you are
where you left it; tap the place you are already in to return to its first
screen. Back goes back: a garment opened from the Laundry returns to the
Laundry, not the wardrobe, and the app is only left from the first place.
Anything that is a task of its own (a scan, a garment, a stain, a listing being
written, an enlarged picture) covers the bar, so it never offers a way out of
the middle of one.

Added to an iPhone's home screen, the app leaves room for the rounded corners
and the home indicator instead of drawing its last labels under them.

### Look the way you like

**Settings → Appearance** lets you choose Light, Dark or **AMOLED** — dark on
true black, which an OLED screen draws by switching those pixels off — or leave
it on Match phone, the default, which follows your phone as the app always has.
All three share one look — soft cards, rounded Nunito type, no outlines (AMOLED
uses a thin hairline instead, since a fill that close to black holds no shape).

The rest is yours to change, and changes as you tap it. Under **Appearance**:
one of six accent colours, round, soft or square corners, and larger words on
top of the phone's own text size. Under **Layout**: the size of the wardrobe's
pictures or a list instead, the place the app opens on, and whether Laundry,
Outfits and Sell sit on the bottom bar or under More. The stage colours do not
change, because they mean something. Your choices travel in a backup, and **Put
it all back** undoes the lot.

**Garments without a photograph** are drawn as a silhouette of what they are (a
jumper, trousers, a sock) in their own colour, so six pairs of grey shorts are
no longer the same grey disc. **Care instructions come with washing symbols**
beside the words: on a garment's page, on each load and when you review a scan.
A symbol is only drawn when it says no more than the label allows: tumble drying
shows one, two or three dots for low, medium and high heat, and a label that
allows 35° shows the 30° tub. An instruction with no symbol is left to the
words, which are always there. The Laundry stages have colours of their own
(amber, blue and green), and the Wardrobe has a row of quick filters (All, Tops,
Bottoms, Outerwear, Needs a label) above the grid, built on the filters it
already had.

### Ask it a question

Most laundry questions are not ones a screen anticipates. What the triangle with
two lines means, whether a jumper that says 30° survives 40°, how much detergent
for half a drum. **Ask**, under **More**, is a plain chat box for those.

It knows what is in your wardrobe, so a garment can be named rather than
described: *can I tumble dry the navy jumper?* It also knows, per garment,
whether the care it holds was **read off a label** or **worked out from the
fabric**, and it is told to say which. That distinction is the one thing here
that can cost you a garment — a rule-table inference relayed with the confidence
of a sewn-in label is how a jumper ends up felted — so it is carried on every
line of the prompt rather than flattened into "it says".

It can only answer. There is no path from a question to a change: it cannot add
a garment, start a wash, or edit a care label. An assistant that acted on a
misread question would be a considerably worse thing to own than one that only
talks.

The conversation lasts as long as the app is open and is gone when you close it.
Nothing you ask is written to the database or held by the server.

### Show what the wardrobe adds up to

What it is made of, which piles it sorts into, what is never worn as against
merely not worn lately, and cost per wear. Spend is kept per currency and never
converted, because a total built on an invented exchange rate is worse than none
— it looks like an answer.

The figure at the top is **readiness**: the share of washable items the app can
actually advise on. It predicts how useful a pile scan will be before you find
out at the machine, and it links straight to the next label worth scanning.

### Sell what you no longer wear

The **Sell** tab turns a garment into a Depop listing ready to paste, and keeps
track of it afterwards. It writes down what a buyer needs to know and suggests a
price to ask. It does not post anything. **Depop takes listings only from its
own app and from partners it invites** onto its listing API, so there is nothing
for an ordinary app to post to, and this one does not drive Depop's website to
pretend there is: you fill in Depop's form yourself, with every field already
worked out and one tap to copy each.

**Sell stands on its own.** It is a section of the app apart from the
wardrobe: a listing starts from photographs you take for it, keeps its own
copies of them, and nothing you do in Sell changes the wardrobe, or the other
way round. Deleting a garment never takes a listing's pictures with it.

**Starting a listing.** The photographs follow the checklist a buyer looks for:
the cover, the back, the brand tag and the size label, each with a line on why,
then any flaws and anything else, up to the eight Depop takes. Nothing is sent
until you tap **Write the listing**. The server then reads up to four of them,
the cover and the labels before the rest, and drafts a title, the brand,
colours, material and size where a label shows them, style words and the flaws
it can see.

**A server that cannot read the photographs does not stop the listing.** They
are stored on the phone before they are sent. If the reading fails you are
offered *Try again*, with the same photographs and not a second set, and *Write
it myself*, which opens a blank draft with them already in it.

**The listing is laid out like Depop's form.** The **description** is ready to
paste, built from fields you can edit, with the same *N / 1,000* and *N / 5
hashtags* counters Depop shows. It always includes a line about flaws and never
says there are none: the app has not examined the garment, and "no flaws" is a
promise it cannot make. The **details** are the ones Depop filters by:
department, brand, size, one of Depop's five conditions, up to two colours,
material, measurements and flaws. The **shipping** note estimates a packed
weight for the label, with *weigh it to be sure*.

**Post on Depop does the copying in Depop's order.** It is the first button
under a draft's status. It saves the listing's photographs to the phone in one
tap, through the share sheet's *Save Images*, so Depop's photo picker finds
them, numbered in the order to add them, cover first. A browser that cannot
share files, which is most desktop ones, downloads them instead. Below that is
**Open Depop**, then every box of Depop's form from top to bottom: the
description, category, brand, condition, size, colours, price and shipping. A
box you type into has its own copy button, and the price is copied as `30`
because Depop's box already shows the dollar sign. A box Depop has a list for
shows the exact choice to make. Each copied box is ticked, so you can see where
you are after switching back from Depop. Anything the listing is still missing
that Depop asks for is named at the top. **I've posted it** at the bottom marks
the listing as listed.

**The price is looked up, then worked out.** *Look up prices* searches Depop and
the shops that sell it new, and shows each match with its price, whether it
**sold** or is still **for sale**, whether it is the *same item* or a *similar*
one, and a link to check. It shows what it dropped and why ("2 not in US
dollars"), so an empty list reads as *nothing usable* and not as *nothing
looked*. The suggested price is arithmetic in the core, deterministic and
tested like every laundry decision, and each step is a sentence on screen:

1. With two or more sales, the middle sold price, asked 12% higher to leave room
   for offers.
2. Otherwise the middle asking price, not marked up: other sellers' prices
   already allow for offers.
3. Otherwise a share of the price new, set by condition.
4. A used garment is never priced above the same product new.
5. Rounded the way listings are priced: to the nearest $5, or a whole dollar
   under $10.

What you paid plays no part, because it is a sunk cost and not a market. Beside
the price is **what you would get**: Depop takes 3.3% + $0.45 of a US sale and
no selling fee, so $30 leaves $28.56. Links that open the same searches on
Depop, on eBay's sold listings and on Google Shopping are always there, and
prices you find yourself can be typed in and join the suggestion.

**Keeping track.** Listings sit under **Drafts**, **Listed** and **Sold**, and
every card shows the price and what is left of it after fees. **I've posted it**
marks one as up. One that has sat for **two weeks** says so on its card, with the
two things that help: drop the price a little, or relist it so it shows as new.
**It sold** asks what it sold for, since offers are common. Sold carries a
running total of what the sales left after fees. A garment you sold is yours to
take out of the wardrobe, from its own page, as with anything you part with.

#### What leaves the phone

The **photographs** go to Gemini through the server, exactly as every scan's do,
on the free-tier terms [set out below](DATA_AND_PRIVACY.md#the-free-tier-is-free-not-private). Up to
four go for a draft, and nothing from the wardrobe goes with them.

Photos added with *From a photo of me*, or used for *Worn today → From a photo*,
**include you, not only your clothes**: your face, your room and anyone beside
you go to the server and on to Gemini in the same way. Use a photo you are
comfortable sending. The cutouts kept on the phone have the surroundings removed
(and the invisible pixels cleared), but the original photo is also kept as the
garment's Worn photo until you delete the garment.

The **price look-up sends text, not pictures.** The two search phrases written
for the listing go to the server, which passes them to
[Tavily](https://tavily.com), a web search service. A Gemini call then reads the
pages that come back, with the listing's title, brand, colours and kind of
garment, to say which are the same item or a similar one. No photograph goes
with it. The server remembers an answer for six hours, so searching again for the
same phrases does not spend more of the allowance.

The **listings stay on the phone.** They are not synced, and nothing is uploaded
in the background.

#### Turning on live prices

Prices come from a web search and not from a model's memory, and the search
needs a key. It is free and takes no card.

1. Sign up at [tavily.com](https://tavily.com) and copy the API key. The free
   plan gives 1,000 searches a month: about 500 listings, since a look-up makes
   two.
2. Set `TAVILY_API_KEY` on the server. On Render that is the dashboard's
   **washing-advice-server → Environment**, and saving it redeploys. Running the
   server yourself, it is an environment variable like the Gemini one:
   `TAVILY_API_KEY=... uv run uvicorn app.main:app`.

Without the key everything else in the Sell tab works. The look-up answers
`notConfigured`, and the listing shows the links to check yourself and takes the
prices you type in.

**The server's endpoints are open**, as the scan endpoints already are. There is
no account, so anyone who finds the server's address could use up the free search
allowance, just as they could the Gemini one. When that happens the search
answers `quotaExceeded` and the app falls back to the same links.

The AI endpoints do have a request limit: by default 20 a minute and 200 a day
from one network address, and 1,000 a day from everyone together, answered with
a 429 and a `Retry-After`. It is kept in the server's memory, so it resets when
the free instance restarts, and it tells people apart by address, so two people
on one network share a quota. It stops a script hammering the server by
accident or in passing, and the daily total puts a ceiling on what a stranger
can spend. It does not stop someone who changes address, and when the daily
total is reached it refuses everyone, you included, until the window moves on.
The numbers are environment settings (see `render.yaml`).

#### What to keep in mind

Every comparable was checked by code after a model read it: its link has to come
from the search itself, its price has to appear on that page, and the price has
to be in US dollars, or it is dropped and counted. A price is still only as good
as what was found.

- **Comparables come only from pages the search has indexed.** A Depop listing
  that is not indexed is invisible to it, and one is only called sold when its
  page says so. The links to Depop's and eBay's own searches are there for what
  it misses.
- **"Similar" is judged from a description of the photographs**, not by
  comparing pictures; a free visual search does not exist. It is a claim to
  check, which is what the link beside every comparable is for.
- **Only US dollars.** Another currency is left out and counted, not converted: a
  figure built on an invented exchange rate looks like evidence and is not.
- **Depop's words are mirrored.** Its condition labels, colour names and category
  paths sit in one table in the core, and the category paths are a
  reconstruction, not Depop's exact wording. The app suggests them and copies
  them; you pick them in Depop.
- **The fees are dated.** 3.3% + $0.45 is Depop's US fee as of 17 October 2026,
  kept in one place with its date, and quoted at the foot of the Sell tab. Depop
  may also charge the 3.3% on shipping a buyer pays, which is not counted. Check
  Depop's fee page before relying on the figure.

---

