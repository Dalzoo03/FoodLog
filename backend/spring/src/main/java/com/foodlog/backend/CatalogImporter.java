package com.foodlog.backend;

import static com.foodlog.backend.ApiModels.CatalogFile;
import jakarta.validation.Validator;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.stream.Collectors;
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
    /** Safe failure reason: chunk number and failure kind only, never records, paths or DB errors. */
    private static final class ChunkFailure extends Exception {
        ChunkFailure(String reason) { super(reason, null, false, false); }
    }
    @Override public void run(ApplicationArguments args) {
        if (file.isBlank()) return;
        String reason = "unexpected error";
        try {
            // Only operator-controlled, normalized public-data files can reach the catalog write path.
            // A directory reads and validates every *.json chunk (name order) first, then imports all
            // of them in one transaction so a bad later chunk rolls back earlier ones.
            var path = Path.of(file);
            List<Path> files;
            if (Files.isDirectory(path)) {
                try (var listing = Files.list(path)) {
                    files = listing.filter(p -> p.getFileName().toString().endsWith(".json")).sorted().toList();
                }
                if (files.isEmpty()) throw new ChunkFailure("no *.json chunks in directory");
            } else files = List.of(path);
            var catalogs = new ArrayList<CatalogFile>(files.size());
            for (int i = 0; i < files.size(); i++) catalogs.add(readChunk(files.get(i), i + 1));
            reason = "database write failed (coordinates or constraints)";
            store.importCatalogs(catalogs);
        } catch (ChunkFailure e) {
            reason = e.getMessage();
            throw failure(reason);
        } catch (Exception e) {
            throw failure(reason);
        }
    }
    private static IllegalStateException failure(String reason) {
        return new IllegalStateException("Public catalog import failed: " + reason
                + "; check normalized input and database locally.");
    }
    private CatalogFile readChunk(Path path, int n) throws ChunkFailure {
        byte[] bytes;
        try (var input = Files.newInputStream(path)) { bytes = input.readNBytes(10_000_001); }
        catch (Exception e) { throw new ChunkFailure("chunk #" + n + " unreadable"); }
        if (bytes.length > 10_000_000) throw new ChunkFailure("chunk #" + n + " exceeds 10MB size limit");
        CatalogFile catalog;
        try { catalog = json.readValue(bytes, CatalogFile.class); }
        catch (Exception e) { throw new ChunkFailure("chunk #" + n + " JSON parse error"); }
        if (catalog == null) throw new ChunkFailure("chunk #" + n + " is empty");
        var violations = validator.validate(catalog);
        if (!violations.isEmpty()) {
            // Property paths only (e.g. places[3].name); never the rejected values.
            var fields = violations.stream().map(v -> v.getPropertyPath().toString())
                    .distinct().sorted().limit(5).collect(Collectors.joining(", "));
            throw new ChunkFailure("chunk #" + n + " validation failed at " + fields);
        }
        return catalog;
    }
}
