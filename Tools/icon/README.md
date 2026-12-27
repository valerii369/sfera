# Иконка Sfera

Знак: колесо восьми сфер с тёплым ядром. Стиль: R2 («реалистичное стекло»), рецепт в `~/Pictures/Иконки — ОСНОВА R2 (стиль по умолчанию)/Рецепт R2`. Плашка: форма иконки Zoom.

    swiftc -O logo.swift -o logo          # варианты A, B, C, D; выбран A
    ./logo l.png A
    ./compose "$HOME/Pictures/Иконки Zoom/0 Стандартная (оригинал).png" l.png s.png 206 818 206 818
    GLINT=none SPEC=0.6 ./style s.png n.png 1.15 -0.03 0.8 0 none 0
    ./real2 n.png s.png AppIcon-Default.png 0.84 1 1 0 0.59
    ./logo m.png A mono                   # знак для строки меню, уменьшить до 1024: logo.png

Готовые файлы: `Resources/Brand/AppIcon-Default.png` и `Resources/Brand/logo.png`. Варианты: `картинки/иконки.png`.
