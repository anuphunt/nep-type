# Design

## Context

Both guides use the same structure: a header with the progress bar, a scroll view holding one vertical stack, and a footer with the buttons. Pages are built by adding views to that stack. See proposal.md for why this changes and the spec for the rules.

## Goals / Non-Goals

**Goals:** one placement rule on both platforms, applied by layout so it follows text size, rotation and keyboard changes.

**Non-Goals:** new drawings or sizes, changes to page text, and iPad- or tablet-specific layouts.

## Decisions

- **Title fixed, body placed below it.** Centring the whole page was rejected because the title would jump between pages. Enlarging the drawings was rejected because it needs new sizes on two platforms. The maintainer approved this layout from mockups, with centred headings.
- **iPhone: spacer views and constraints.** After a page is built, a spacer goes between heading and body and another after the body. The stack is asked to fill the scroll view's height. Priorities below the text's own compression resistance make it scroll rather than squeeze. Auto Layout then redoes the split on any size change, with no layout code.
- **Android: the stack sets the gap while measuring.** A small `LinearLayout` subclass measures its natural height, then sets the body's top margin from a pure function of the free space. The scroll view fills its viewport, so the stack learns the available height. `layout_weight` was rejected because it cannot express the minimum and maximum.
- **The "Keyboard is on" status counts as part of the heading,** because it describes the page and would look misplaced left-aligned under a centred title.
- **Large text needs no special case.** Larger text leaves less free space, so the same rule already moves the page towards the top and then to scrolling.

## Risks / Trade-offs

- [Short pages still show a gap above the buttons on very tall phones] → Accepted: the limit of 110 keeps the body close to its title.
- [Opening "I can't find it" makes the body taller, so it moves up] → Accepted: the link is replaced by the text it reveals.
