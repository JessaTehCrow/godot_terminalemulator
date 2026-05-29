# Blackfeather ANSI specsheet

___

## Contents

- [Blackfeather ANSI specsheet](#blackfeather-ansi-specsheet)
  - [Contents](#contents)
  - [Terminology](#terminology)
  - [Starting Sequences](#starting-sequences)
  - [Sequences](#sequences)
    - [CSI](#csi)
      - [CSI Colors \& Attributes](#csi-colors--attributes)
        - [Extended Color](#extended-color)
    - [OCS](#ocs)
    - [ESC](#esc)
    - [DEC](#dec)
    - [Control](#control)

___

## Terminology

> `Parameters`
> ANSI parameters are usually split between `;` or `:`
> (For example `0;32` are 2 parameters of `0` and `32`)

> `OP`
> Optional Parameter. (Usually) defaults to 1

> `*OP`
> Any amount of parameters, does not have a default

> `MP`
> Mandatory parameter. Sequence will (usually) be ignored without it.

> `TP`
> Text parameter

___

## Starting Sequences

> `ESC` : `\u001b`
> Starting sequence for all ansi codes

> `CSI` : `ESC [`
> Starting sequence for CSI

> `OCS` : `ESC ]`
> Starting sequence for OSC

> `FE` : `ESC (7|8|D|M|E)`
> Sequence for Final Byte operations

> `DEC` : `ESC [ ?`
> Starting sequence for DEC

> `Control` : `\n | \t | \r | \b | \u0007`
> Sequence for base control sequences

> `BELL` : `\u0007`
> Sequence ender for OCS


___

## Sequences

### CSI

This section has all CSI sequences, and what they do

> **Insert Characters**
> `ICH` : `CSI OP @`
> Insert `OP` characters at cursor
>
> **Notes**
> Does not wrap
> Characters scrolled off to the right are lost forever.

> **Cursor Up**
> `CUU` : `CSI OP A`
> Move cursor `OP` lines up
>
> **Notes**
> Does not scroll when reaching the top

> **Cursor Down**
> `CUD` : `CSI OP B`
> Move cursor `OP` lines right
>
> **Notes**
> Does not wrap when reaching the right

> **Cursor Forward**
> `CUF` : `CSI OP C`
> Move cursor `OP` lines right
>
> **Notes**
> Does not wrap when reaching the right

> **Cursor Backward**
> `CUB` : `CSI OP D`
> Move cursor `OP` lines left
>
> **Notes**
> Does not wrap when reaching th eleft

> **Cursor Nextline**
> `CNL` : `CSI OP E`
> Move cursor `OP` lines down
>
> **Notes**
> Scrolls if cursor reaches bottom of scroll region
> Resets cursor to begin of line

> **Cursor Previous line**
> `CPL` : `CSI OP F`
> Move cursor `OP` lines up
>
> **Notes**
> Scrolls if cursor reaches top of scroll region
> Resets cursor to begin of line

> **Cursor Horizontal Absolute**
> `CHA` : `CSI OP G` or ```CSI OP ` ```
> Set cursor's x position to `OP`

> **Cursor Position**
> `CUP` : `CSI OP ; OP1 H` or `CSI OP ; OP1 f`
> Set cursor's x to `OP` and cursor's y to `OP1`

> **Cursor Horizontal Tab**
> `CHT` : `CSI OP I`
> Move cursor to next `OP` tab
>
> **Notes**
> Does not scroll, clamps at screen

> **Insert Line**
> `IL` : `CSI OP L`
> Insert `OP` empty lines at cursor
>
> **Notes**
> No effect outside of scroll region
> Scrolled lines are lost forever

> **Delete Line**
> `DL` : `CSI OP M`
> Removes `OP` lines at cursor
>
> **Notes**
> No effect outside of scroll regions
> Creates blank lines at bottom of scroll region

> **Delete Character**
> `DCH` : `CSI OP P`
> Delete `OP` characters from cursor
>
> **Notes**
> Characters to right of cursor are shifted left
> Does not respect line wraps

> **Scroll Up**
> `SU` : `CSI OP S`
> Scroll text up `OP` lines
>
> **Notes**
> Moves top-most line into scrollback
> Has no effect outside of scroll region

> **Scroll Down**
> `SD` : `CSI OP T`
> Scroll text down `OP` lines
>
> **Notes**
> Does not pull back from scrollback
> Has no effect outside of scroll region

> **Erase Character**
> `ECH` : `CSI OP X`
> Erases characters `OP` right of cursor
>
> **Notes**
> Does not slide characters to left

> **Set Graphical Rendition**
> `SGR` : `CSI *OP m`
> Set colors and attributes
> See [Colors and attributes](#csi-colors--attributes) for use

> **Cursor Back Tab** *(No, not cock and ball torture)*
> `CBT` : `CSI OP Z`
> Moves cursor to previous `OP` tab
>
> **Notes**
> Clamps to 0

> **Vertical Position Absolute**
> `VPA` : `CSI OP d`
> Set cursor's y to `OP`

> **Erase in Display**
> `ED` : `CSI OP J`
> Clears screen, where `OP`:
> `0` : Clears remaining of screen from cursor
> `1` : Clears screen up to cursor
> `2` : Clears entire screen
> `3` : Clears entire screen and history
> `4` : Clear scroll region and leave header/footer intact
> `5` : Clear history

> **Erase in Line**
> `EL` : `CSI OP K`
> Clears line, where `OP`:
> `0` : Clears remaining of line from cursor
> `1` : Clears line up to cursor
> `2` : Clears entire line


> **Soft Reset**
> `DECSTR` : `CSI ! p`
> Resets most terminal settings
>
> Resets the following:
> Colors & Attributes
> Scroll region
> Mouse report
> Focus report

> **Hard Reset**
> `RIS` : `ESC c` 
> Resets all terminal settings
>
> Resets all things soft reset does
> Also resets the following:
> Screen and scroll history
> Cursor position

#### CSI Colors & Attributes

This section gets its own category, because of how much stuff there is in it

> `CSI *OP m`
> Designates color and attribute sequence

> `OP` = `0-29`, `53-56`
> `0` : Reset all attributes, and colors
> `1`, `22`: Set or Reset bold
> `2`, `22`: Set or Reset dim
> `3`, `23`: Set or Reset italic
> `4`, `24`: Set or Reset underline
> `5`, `6`, `25`, `26`: Set or Reset blinking
> `7`, `27`: Set or Reset inverted
> `8`, `28`: Set or Reset hidden
> `9`, `29`: Set or Reset strikethrough
> `53`, `55`: Set or Reset overline
> `54`, `56`: Set or Reset rainbow

> `OP` = `30-39`, `40-49`
> Set foreground or background color, where `OP`:
> `30`, `40`: set foreground or background to Black
> `31`, `41`: set foreground or background to Red
> `32`, `42`: set foreground or background to Green
> `33`, `43`: set foreground or background to Yellow
> `34`, `44`: set foreground or background to Blue
> `35`, `45`: set foreground or background to Purple
> `36`, `46`: set foreground or background to Cyan
> `37`, `47`: set foreground or background to White
> `38`, `48`: set foreground or background to [Extended Color](#extended-color)
> `39`, `49`: reset foreground or background to Default color

> `OP` = `90-97`, `100-107`
> Set foreground or background color, where `OP`:
> `90`, `100`: set foreground or background to Bright Black
> `91`, `101`: set foreground or background to Bright Red
> `92`, `102`: set foreground or background to Bright Green
> `93`, `103`: set foreground or background to Bright Yellow
> `94`, `104`: set foreground or background to Bright Blue
> `95`, `105`: set foreground or background to Bright Purple
> `96`, `106`: set foreground or background to Bright Cyan
> `97`, `107`: set foreground or background to Bright White

##### Extended Color

Extended color has 2 modes:
- `2` : "True color" mode
- `5` : 8 bit color

> `True color` : `38 ; 2 ; MP ; MP1 ; MP2`
> where `MP` is red, `MP1` is green, `MP2` is blue.
> From `0` to `255`

> `8 bit color` : `38 ; 5 ; MP`vv
> Where `MP` is the color index
> ![imeg](https://i.sstatic.net/L6yhm.png)

___

### OCS

> **Set title**
> `OCS 2 ; TP BELL`
> Set window title to `TP`

___

### ESC

> **Save cursor**
> `ESC 7`
> Save cursor position
>
> **Notes**
> Does not preserve attributes and colors

> **Restore Cursor**
> `ESC 8`
> Restore cursor position

> **Move cursor down**
> `ESC D`
> Move cursor down 1 line 
>
> **Notes**
> Does not reset cursor to begin of line
> Scrolls if at the bottom of scroll region

> **Move cursor up**
> `ESC M`
> Move cursor up 1 line
>
> **Notes**
> Does not reset cursor to begin of line
> Scrolls if at top of scroll region

> **Cursor Nextline**
> `ESC E`
> Move cursor down 1 line 
>
> **Notes**
> Resets cursor to begin of line
> Scrolls if at the bottom of scroll region

___

### DEC

> **Set Top and Bottom Scroll Region**
> `DECSTMB` : `CSI OP ; OP1 r`
> Set scroll region. Starting at line `OP` to line `OP1`
>
> **Notes**
> Scroll region is inclusive on both sides.

> **Toggle on**
> `CSI ? MP h`
> Where `MP`:
> `7`  : Turn on auto wrap
> `25` : Turn on hidden cursor
> `47`, `1047` : Swap to alt buffer
> `1000` : Turn on mouse reporting
> `1004` : Turn on focus reporting
> `1006` : Set mouse report mode to cell
> `1016` : Set mouse report mode to pixel
> `1048` : Save cursor
> `1049` : Save cursor, Swap to alt buffer, Clear buffer

> **Toggle off**
> `CSI ? MP l`
> Where `MP`:
> `7`  : Turn off auto wrap
> `25` : Turn off hidden cursor
> `47`, `1047` : Swap to normal buffer
> `1000` : Turn off mouse reporting
> `1004` : Turn off focus reporting
> `1006` : Set mouse report mode to cell
> `1016` : Set mouse report mode to pixel
> `1048` : Restore cursor
> `1049` : Swap to normal buffer, restore cursor
___

### Control

> **Backspace**
> `\b`
> Moves cursor back one, and clears character
>
> **Notes**
> Does not wrap back

> **Newline**
> `\n`
> Moves cursor down, scrolling if needed.
>
> **Notes**
> Resets cursor to begin of line

> **Carriage return**
> `\r`
> Sets cursor to begin of line

> **Tab**
> `\t`
> Moves cursor to next tab location
>
> **Notes**
> Clamps to screen
> Does not wrap

> **Bell / Notification**
> `\u0007`
> Plays notification on terminal window

___