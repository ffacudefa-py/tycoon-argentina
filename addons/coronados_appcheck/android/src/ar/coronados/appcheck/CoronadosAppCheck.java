package ar.coronados.appcheck;

import android.app.Activity;

import com.google.android.play.core.integrity.IntegrityManager;
import com.google.android.play.core.integrity.IntegrityManagerFactory;
import com.google.android.play.core.integrity.IntegrityTokenRequest;
import com.google.android.play.core.integrity.IntegrityTokenResponse;
import com.google.android.gms.tasks.OnFailureListener;
import com.google.android.gms.tasks.OnSuccessListener;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.util.HashSet;
import java.util.Set;

/**
 * Firebase App Check para Coronados de Gloria (15.5), sin el SDK de Firebase.
 *
 * El juego (scripts/auth/app_check.gd) pide un desafío a App Check por REST,
 * llama a requestToken(desafío, número de proyecto) y este plugin le pide a
 * Google Play un token de integridad ("classic request" de Play Integrity) con
 * ese desafío como nonce. El token vuelve por la señal integrity_token y el
 * juego lo canjea por el token de App Check (exchangePlayIntegrityToken).
 *
 * Señales: integrity_token(id, token) · integrity_error(id, mensaje)
 */
public class CoronadosAppCheck extends GodotPlugin {

    public CoronadosAppCheck(Godot godot) {
        super(godot);
    }

    @Override
    public String getPluginName() {
        return "CoronadosAppCheck";
    }

    @Override
    public Set<SignalInfo> getPluginSignals() {
        Set<SignalInfo> s = new HashSet<>();
        s.add(new SignalInfo("integrity_token", Integer.class, String.class));
        s.add(new SignalInfo("integrity_error", Integer.class, String.class));
        return s;
    }

    @UsedByGodot
    public void requestToken(final int id, final String nonce, final String projectNumber) {
        Activity a = getActivity();
        if (a == null) {
            emitSignal("integrity_error", id, "sin actividad");
            return;
        }
        try {
            IntegrityManager im = IntegrityManagerFactory.create(a.getApplicationContext());
            im.requestIntegrityToken(IntegrityTokenRequest.builder()
                    .setNonce(nonce)
                    .setCloudProjectNumber(Long.parseLong(projectNumber))
                    .build())
                .addOnSuccessListener(new OnSuccessListener<IntegrityTokenResponse>() {
                    @Override
                    public void onSuccess(IntegrityTokenResponse r) {
                        emitSignal("integrity_token", id, r.token());
                    }
                })
                .addOnFailureListener(new OnFailureListener() {
                    @Override
                    public void onFailure(Exception e) {
                        emitSignal("integrity_error", id, String.valueOf(e.getMessage()));
                    }
                });
        } catch (Exception e) {
            emitSignal("integrity_error", id, String.valueOf(e.getMessage()));
        }
    }
}
