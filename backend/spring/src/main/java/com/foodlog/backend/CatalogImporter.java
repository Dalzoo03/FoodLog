package com.foodlog.backend;

import static com.foodlog.backend.ApiModels.CatalogFile;
import jakarta.validation.Validator;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.stereotype.Component;
import tools.jackson.databind.ObjectMapper;

@Component
public class CatalogImporter implements ApplicationRunner {
    private final String file;
    private final ObjectMapper json;
    private final Validator validator;
    private final PlaceStore store;
    public CatalogImporter(@Value("${foodlog.catalog-file}") String file, ObjectMapper json, Validator validator, PlaceStore store) {
        this.file = file; this.json = json; this.validator = validator; this.store = store;
    }
    @Override public void run(ApplicationArguments args) {
        if (file.isBlank()) return;
        try {
            // Only operator-controlled, normalized public-data files can reach the catalog write path.
            // A directory imports each *.json chunk in name order; every chunk keeps the same file limits.
            var path = Path.of(file);
            List<Path> files;
            if (Files.isDirectory(path)) {
                try (var listing = Files.list(path)) {
                    files = listing.filter(p -> p.getFileName().toString().endsWith(".json")).sorted().toList();
                }
                if (files.isEmpty()) throw new IllegalArgumentException();
            } else files = List.of(path);
            for (var chunk : files) importFile(chunk);
        } catch (Exception e) {
            // Fail startup without printing records, paths or database exceptions.
            throw new IllegalStateException("Public catalog import failed; check normalized input and database locally.");
        }
    }
    private void importFile(Path path) throws Exception {
        byte[] bytes;
        try (var input = Files.newInputStream(path)) { bytes = input.readNBytes(10_000_001); }
        if (bytes.length > 10_000_000) throw new IllegalArgumentException();
        var catalog = json.readValue(bytes, CatalogFile.class);
        if (catalog == null || !validator.validate(catalog).isEmpty()) throw new IllegalArgumentException();
        store.importCatalog(catalog);
    }
}
