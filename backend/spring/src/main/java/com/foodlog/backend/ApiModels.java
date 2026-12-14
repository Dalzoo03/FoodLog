package com.foodlog.backend;

import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

public final class ApiModels {
    private ApiModels() {}

    public enum Source { SEOUL_GENERAL, SEOUL_REST, SEOUL_BAKERY, MOIS_GENERAL, MOIS_REST, MOIS_BAKERY }
    public enum BusinessStatus { OPEN, CLOSED, OTHER }

    public record CatalogFile(@NotBlank @Pattern(regexp = "EPSG:4326") String crs,
                              @NotEmpty @Size(max = 10000) List<@NotNull @Valid PublicPlaceInput> places) {}
    public record PublicPlaceInput(
            @NotNull Source source,
            @NotBlank @Size(max = 40) String districtCode,
            @NotBlank @Size(max = 100) String managementId,
            @NotBlank @Size(max = 200) String name,
            @NotBlank @Size(max = 500) String address,
            @NotNull @Size(max = 100) String category,
            Double latitude, Double longitude,
            @NotNull BusinessStatus businessStatus,
            @NotBlank @Size(max = 40) String sourceUpdatedAt) {}
    public record PublicPlace(UUID id, Source source, String districtCode, String managementId,
                              String name, String address, String category, Double latitude, Double longitude,
                              BusinessStatus businessStatus, String sourceUpdatedAt,
                              Integer distanceMeters) {}
    public record PublicSelection(@NotNull UUID publicPlaceId) {}
    public record ManualRestaurant(@NotBlank @Size(max = 200) String name,
                                   @NotNull @Size(max = 500) String address,
                                   Double latitude, Double longitude) {}
    public record Restaurant(UUID id, String origin, UUID publicPlaceId, String name, String address,
                             Double latitude, Double longitude, OffsetDateTime createdAt) {}
    public record VisitInput(@NotNull @PastOrPresent LocalDate visitedOn, @NotNull @Size(max = 10000) String memo) {}
    public record Visit(UUID id, UUID restaurantId, LocalDate visitedOn, String memo,
                        OffsetDateTime createdAt, OffsetDateTime updatedAt) {}
    public record SearchPlace(String id, String name, String address, String category,
                              double latitude, double longitude, String link) {}
}
