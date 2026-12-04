package fr.tilleuls.mediatheque.api;

import io.qameta.allure.Epic;
import io.qameta.allure.Feature;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;

// MED-403 : l'étiquette des métriques ne doit jamais contenir un identifiant.
@Epic("API")
@Feature("Métriques")
class RouteTest {

    @Test
    void un_document_est_regroupe_sous_le_gabarit_de_sa_route() {
        assertEquals("/api/documents/{code}", ServeurApi.route("/api/documents/L-12345"));
    }

    @Test
    void les_reservations_d_un_adherent_sont_regroupees() {
        assertEquals("/api/adherents/{numero}/reservations", ServeurApi.route("/api/adherents/A-0001/reservations"));
    }

    @Test
    void les_routes_fixes_gardent_leur_chemin() {
        assertEquals("/api/documents", ServeurApi.route("/api/documents"));
        assertEquals("/health", ServeurApi.route("/health"));
    }

    @Test
    void un_chemin_inconnu_est_regroupe_sous_autre() {
        assertEquals("autre", ServeurApi.route("/wp-admin/login.php"));
    }
}
