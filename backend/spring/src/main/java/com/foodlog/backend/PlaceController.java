package com.foodlog.backend;

import static com.foodlog.backend.ApiModels.*;
import jakarta.validation.Valid;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

@RestController
public class PlaceController {
    private final PlaceStore store;
    private final NaverSearchService naver;
    public PlaceController(PlaceStore store, NaverSearchService naver) { this.store = store; this.naver = naver; }

    @GetMapping("/health") public Map<String, String> health() { return Map.of("status", "ok"); }
    @GetMapping("/places") public Map<String, List<SearchPlace>> naver(@RequestParam String q) {
        return Map.of("places", naver.search(q));
    }
    @GetMapping("/public-places") public Map<String, List<PublicPlace>> search(
            @RequestParam String q, @RequestParam(defaultValue = "false") boolean includeClosed,
            @RequestParam(required = false) Double lat, @RequestParam(required = false) Double lon) {
        return Map.of("places", store.search(q, includeClosed, lat, lon));
    }
    @GetMapping("/public-places/nearby") public Map<String, List<PublicPlace>> nearby(
            @RequestParam(required = false) Double lat, @RequestParam(required = false) Double lon,
            @RequestParam(required = false) Integer radiusMeters, @RequestParam(required = false) Integer limit) {
        return Map.of("places", store.nearby(lat, lon, radiusMeters, limit));
    }
    @GetMapping("/public-places/{id}") public PublicPlace publicPlace(@PathVariable UUID id) { return store.publicPlace(id); }
    @GetMapping("/restaurants") public Map<String, List<Restaurant>> restaurants(@RequestParam(defaultValue = "0") int offset) {
        return Map.of("restaurants", store.restaurants(offset));
    }
    @GetMapping("/restaurants/{id}") public Restaurant restaurant(@PathVariable UUID id) { return store.restaurant(id); }
    @PostMapping("/restaurants/from-public") public Restaurant fromPublic(@Valid @RequestBody PublicSelection input) {
        return store.savePublic(input.publicPlaceId());
    }
    @PostMapping("/restaurants/manual") @ResponseStatus(HttpStatus.CREATED)
    public Restaurant manual(@Valid @RequestBody ManualRestaurant input) { return store.saveManual(input); }
    @PutMapping("/restaurants/{id}") public Restaurant updateManual(@PathVariable UUID id, @Valid @RequestBody ManualRestaurant input) {
        return store.updateManual(id, input);
    }
    @DeleteMapping("/restaurants/{id}") @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteRestaurant(@PathVariable UUID id) { store.deleteRestaurant(id); }
    @GetMapping("/restaurants/{id}/visits") public Map<String, List<Visit>> visits(@PathVariable UUID id, @RequestParam(defaultValue = "0") int offset) {
        return Map.of("visits", store.visits(id, offset));
    }
    @PostMapping("/restaurants/{id}/visits") @ResponseStatus(HttpStatus.CREATED)
    public Visit createVisit(@PathVariable UUID id, @Valid @RequestBody VisitInput input) { return store.createVisit(id, input); }
    @GetMapping("/visits/{id}") public Visit visit(@PathVariable UUID id) { return store.visit(id); }
    @PutMapping("/visits/{id}") public Visit updateVisit(@PathVariable UUID id, @Valid @RequestBody VisitInput input) {
        return store.updateVisit(id, input);
    }
    @DeleteMapping("/visits/{id}") @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteVisit(@PathVariable UUID id) { store.deleteVisit(id); }
}
