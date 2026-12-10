.PHONY: iso live-iso

iso:
	$(if $(wildcard out/packages/linux-[0-9]*-1-x86_64.spk),,./build.sh kernel)
	./build.sh iso diagnostic

live-iso:
	./build.sh iso
