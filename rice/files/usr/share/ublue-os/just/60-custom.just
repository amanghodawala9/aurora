# vim: set ft=make :

# Switch desktop theme: menu, or e.g. `ujust rice nord`, `ujust rice next`
[group('Rice')]
rice *ARGS:
    @/usr/bin/rice {{ ARGS }}
