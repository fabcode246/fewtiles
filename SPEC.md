# FewTiles — the product, in its own words

Only the author's statements. Nothing inferred, nothing added.

---

## What it is

> soo yk how the ai stuff are now done primarily through chat windows. well i wanna give LLMs
> ability to give UI interfaces on the fly. basically generate interfaces with a library that
> enforces a standard so that barely any effort needs to be put forth by the LLM to make it
> look good, we will use bento grid sort of layout system, with a proper grid system. then we
> can make primitives. and we can then build panels. each panel consist of primitives.
> primitive can be a button, a text field, prompt window, slider(vertical & horizontal), image
> display, etc

> ALSO the core of this is that this whole thing isnt merely a .md suggestion, its code
> library standard enforcement

## Platform

> thing is i want this framework/library to be platform independent, it should work as webUI,
> appUI and just a random popup typa thing that can show up while im talking to you for
> instance. you can give skins, themes, but thats also again a user defined thing and not LLM
> decided thing. LLM just can choose from active themes. and you can set the LLM to prefer a
> certain theme for certain things. use our own format. lets go for some of the primitives for
> now. Name of project is FewTiles

> well i want pretty optimised multi platform compability, typescript may or may not be the
> ideal choice due to performance hurdles like using electron to run the appUI and soo we
> would like an option that is multi platform and performant and also not a resource hog

> lets go with Zig, and lets do native popup

## The grid — cells, scaling, merging

> its not interactive... also ahh are you sure its following a grid, as in each tile gotta
> scale from the total size and will be like 1x2 4x3 typa grids, with each tile being a square
> box

> alright soo here is a the core idea, say there is a cell that is 32x32 px and well due to
> scaling it becomes 64x64 now it will get split into 4 cells, this is how scaling works, if
> its not divisible in whole numbers, dont. keep a minimum cell. each primitive can be in the
> integer number of cell width and cell height. and that is how bento grid is gonna work.
> each cell will always be squares, primitives and components doesnt need to be.

> each cell can be around the size of this image, that is the power of 2 or multiple of 32

> no no ahh cells do scale, but the merging happens when it grows to something that is
> multiple.

> no like see it can be like 37x37 and all when scaling. but if its multiple of 32 then it
> merges. if that makes sense. otherwise just scale as a square. also everything will be
> anchored from dead center of the window

> why are the cells 37x37 the 37 number was merely stated by me as a figurative example on how
> it will scale, you so far have also introduced absolutely no ways to scale it soo how will it
> be 37x37??

## Components and panels

> now we can also primitives are fullfledged components, not something you composite in
> another panel, panel is just a container that holds components

## Open in the author's own words

> 140px?? alr we can use that.

> ALSO the core of this is that this whole thing isnt merely a .md suggestion, its code
> library standard enforcement
