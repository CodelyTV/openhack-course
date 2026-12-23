import { constants, copyFileSync, readdirSync, rmSync } from "node:fs";
import { join } from "node:path";

const productsDirectory = join(import.meta.dirname, "..", "public", "products");
const loadProductsCount = 120;
const loadImagePattern = /^load-product-\d+\.jpg$/;

const files = readdirSync(productsDirectory);

for (const file of files.filter((name) => loadImagePattern.test(name))) {
	rmSync(join(productsDirectory, file));
}

const sourceImages = files
	.filter((file) => file.endsWith(".jpg") && !loadImagePattern.test(file))
	.sort();

for (let index = 1; index <= loadProductsCount; index += 1) {
	copyFileSync(
		join(productsDirectory, sourceImages[index % sourceImages.length]),
		join(productsDirectory, `load-product-${index}.jpg`),
		constants.COPYFILE_FICLONE,
	);
}
