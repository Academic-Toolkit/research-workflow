::: newpage
::: title

Sleep is said to help memory [cite: a review of sleep and memory].
We asked whether a nap helps people recall words ("free recall").

# Method

## Participants

The sample comprised {{N}} adults ({{NNap}} in the nap group), aged 18 to 35 years (*M* = {{AgeM}}, *SD* = {{AgeSD}}).

::: blank B. Sample
How the participants were recruited.
:::

::: todo A. Example
Add the ethics approval.
:::

## Statistical Analysis

We used R, version 4.6.2 [@rcore2026], with the lavaan package [@rosseel2012].
Both tests are old (p. 245 of the later paper) [@satorra2010, p. 245; @chen2007].
Models were compared with a scaled difference test [@satorra2010; @satorra2001] and by change in fit [@chen2007, p. 501].
@satorra2001 describe the test, and robust versions of the fit indexes are the default (lavaan; {@rosseel2012}).
The participants' answers were coded by R&D staff at a rate of 100% (file name: nap_study #2).

# Results

{{ref:recall}} gives the means. The nap group recalled more words, *t*(118) = 2.31, *p* = .023, as {{ref:means}} shows.

::: table recall

::: figure means

### Exploratory Results

The *interaction* *term* was not significant, *b* = −0.12, 95% CI [−0.40, 0.16].

::: outline
- Whether the size of the effect depends on age.
- What a longer nap would add.
:::
