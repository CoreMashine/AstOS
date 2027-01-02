Данный документ содержит инструкции по сборке, запуску и отладке операционной системы AstOS. Проект написан на ассемблере (NASM) для архитектуры x86 (32-bit) и формирует ELF-бинарник с заголовком Multiboot.

## 1. Зависимости

Для сборки и запуска требуется окружение Linux (или WSL2). Установите необходимые инструменты:

**Ubuntu / Debian:**
```bash
sudo apt update
sudo apt install nasm gcc binutils qemu-system-x86 grub-pc-bin xorriso mtools
```

**Fedora / RHEL:**
```bash
sudo dnf install nasm gcc binutils qemu-system-x86 grub2-tools xorriso mtools
```

**Arch Linux:**
```bash
sudo pacman -S nasm gcc binutils qemu-desktop grub xorriso mtools
```

## 2. Ручная сборка

Оригинальный метод из файла `инструкция bash.txt`. Выполните в корневой директории репозитория:

```bash
nasm -f elf32 -Ox AstOS_kernel.asm -o kernel.o && \
nasm -f elf32 -Ox IO.asm -o io.o && \
nasm -f elf32 -Ox fat32.asm -o fat32.o && \
nasm -f elf32 -Ox tafas.asm -o tafas.o && \
nasm -f elf32 -Ox syscall.asm -o syscall.o && \
nasm -f elf32 -Ox lsm_to_bp_deamon.asm -o lsm_to_bp_deamon.o && \
nasm -f elf32 -Ox text_editor.asm -o text_editor.o && \
ld -m elf_i386 -T linker.ld kernel.o io.o fat32.o tafas.o syscall.o lsm_to_bp_deamon.o text_editor.o -o AstOS.elf
```

## 3. Автоматизированная сборка (Makefile)

Для удобства рекомендуется создать файл `Makefile` в корне репозитория со следующим содержимым:

```makefile
ASM = nasm
LD = ld
QEMU = qemu-system-i386

ASM_FLAGS = -f elf32
LD_FLAGS = -m elf_i386 -T linker.ld

SRCS = AstOS_kernel.asm IO.asm fat32.asm tafas.asm syscall.asm lsm_to_bp_deamon.asm text_editor.asm
OBJS = $(SRCS:.asm=.o)
TARGET = AstOS.elf
ISO_TARGET = AstOS.iso

all: $(TARGET)

$(TARGET): $(OBJS)
	$(LD) $(LD_FLAGS) $(OBJS) -o $(TARGET)

%.o: %.asm
	$(ASM) $(ASM_FLAGS) $< -o $@

clean:
	rm -f $(OBJS) $(TARGET)
	rm -rf iso_directory

run: $(TARGET)
	$(QEMU) -kernel $(TARGET) -m 64M

iso: $(TARGET)
	mkdir -p iso_directory/boot/grub
	cp $(TARGET) iso_directory/boot/
	echo 'set timeout=0' > iso_directory/boot/grub/grub.cfg
	echo 'set default=0' >> iso_directory/boot/grub/grub.cfg
	echo 'menuentry "AstOS" {' >> iso_directory/boot/grub/grub.cfg
	echo '  multiboot /boot/AstOS.elf' >> iso_directory/boot/grub/grub.cfg
	echo '  boot' >> iso_directory/boot/grub/grub.cfg
	echo '}' >> iso_directory/boot/grub/grub.cfg
	grub-mkrescue -o $(ISO_TARGET) iso_directory 2>/dev/null

run-iso: iso
	$(QEMU) -cdrom $(ISO_TARGET) -m 64M

.PHONY: all clean run iso run-iso
```

**Основные команды:**
- `make` — сборка ядра.
- `make run` — сборка и запуск в QEMU.
- `make iso` — создание загрузочного ISO-образа.
- `make clean` — очистка артефактов сборки.

## 4. Запуск

**Прямая загрузка ядра (быстрый режим):**
```bash
qemu-system-i386 -kernel AstOS.elf -m 64M
```

**Загрузка с ISO-образа (эмуляция реального загрузчика GRUB):**
```bash
make iso
qemu-system-i386 -cdrom AstOS.iso -m 64M
```

## 5. Решение проблем (Troubleshooting)

**Ошибка: `nasm: fatal: unable to open input file`**
- *Причина:* Файл не найден или неверно указан регистр букв.
- *Решение:* Проверьте имена файлов. Linux чувствителен к регистру (`AstOS_kernel.asm`, а не `astos_kernel.asm`).

**Ошибка: `ld: cannot open linker script file linker.ld`**
- *Причина:* Файл `linker.ld` отсутствует в текущей директории.
- *Решение:* Убедитесь, что вы выполняете команду в корне репозитория.

**Ошибка: `qemu: could not load kernel` или черный экран**
- *Причина:* Отсутствует или поврежден заголовок Multiboot, либо неверно указана точка входа `_start`.
- *Решение:* Проверьте наличие корректного Multiboot-заголовка и директивы `global _start` в `AstOS_kernel.asm`.

**Ошибка: `grub-mkrescue: command not found`**
- *Причина:* Не установлены утилиты для создания ISO.
- *Решение:* Установите пакеты `grub-pc-bin`, `xorriso` и `mtools`.

**Ошибки линковки: `undefined reference to ...`**
- *Причина:* Вызов функций или меток, которые не объявлены как глобальные.
- *Решение:* Добавьте директиву `global` перед именем функции в соответствующем `.asm` файле (например, `global print_string`).

**Проблемы при сборке в Windows (CMD / PowerShell)**
- *Причина:* Синтаксис Bash (`&&` и переносы строк) некорректно обрабатывается стандартной консолью Windows.
- *Решение:* Используйте WSL2, Git Bash или предоставленный `Makefile` вместе с `mingw32-make`.

---
*Примечание: При добавлении новых `.asm` файлов в проект не забудьте обновить переменную `SRCS` в Makefile и команду линковки.*
