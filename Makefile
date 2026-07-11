ODIN ?= odin
TARGET ?= microui-studio

.PHONY: run build check check-strict clean

run:
	$(ODIN) run . -debug

build:
	$(ODIN) build . -out:$(TARGET) -o:speed

check:
	$(ODIN) check . -vet

check-strict:
	$(ODIN) check . -vet -strict-style

clean:
	rm -f $(TARGET)
