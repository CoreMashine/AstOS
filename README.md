# AstOS

32-битная операционная система на x86 ассемблере (NASM). Собственная файловая система TAFAS с B+ деревом, поддержка FAT32, ACPI shutdown, текстовый редактор, shell с системными вызовами.

## Возможности

- Загрузка через GRUB (Multiboot)
- Две файловые системы: TAFAS (собственная, B+ дерево) и FAT32
- ACPI shutdown через парсинг FADT/RSDT
- Shell с командами: open, new, delete, copy, move, rename, go, info, help, poweroff, color, hexwrite, deamon-tafas-on/off
- Текстовый редактор (Ctrl+S/O, стрелки, Home/End)
- Системные вызовы через int 0x80
- Переключение Protected Mode <-> Real Mode для BIOS-вызовов
- LBA48 PIO-драйвер

## Структура

- `AstOS_kernel.asm` — ядро, shell, ACPI, PM/RM переключения
- `tafas.asm` — TAFAS и B+ дерево
- `fat32.asm` — драйвер FAT32
- `IO.asm` — ввод-вывод, клавиатура, LBA48
- `syscall.asm` — таблица системных вызовов
- `text_editor.asm` — текстовый редактор
- `lsm_to_bp_deamon.asm` — демон перевода LSM в B+ дерево
- `linker.ld` — скрипт линковки
- `docs vX.X/` — документация (BUILD.md, KERNEL.md, SYSCALLS.md, TAFAS_SPEC.md)

## Лицензия

MIT. См. файл LICENSE.
