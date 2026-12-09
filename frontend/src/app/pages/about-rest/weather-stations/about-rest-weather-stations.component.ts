import { JsonPipe } from '@angular/common';
import { ChangeDetectionStrategy, Component, inject } from '@angular/core';
import { WeatherStationDefs, isAuditField } from '../../../api-types';
import { DataMartMarkdownComponent, IndentPipe } from '../../../components/datamart-markdown/datamart-markdown.component';
import { ApplicationStateService } from '../../../services/application-state.service';

@Component( {
    selector: 'about-rest-weather-stations',
    templateUrl: './about-rest-weather-stations.component.html',
    changeDetection: ChangeDetectionStrategy.Eager,
    imports: [
        DataMartMarkdownComponent,
        JsonPipe,
        IndentPipe,
    ]
} )
export class AboutRestWeatherStationsComponent {
    applicationStateService = inject( ApplicationStateService )

    attributes = WeatherStationDefs
        .filter( f => f.description && !isAuditField( f ) )
        .map( f => `\`${ f.name }\` | ${ f.apiType } | ${ f.description }` )
        .join( '\n' )

    //  curl --url 'https://nr-bcws-datamart-app-int-api.azurewebsites.net/api/weather_stations?$filter=STATION_CODE%20eq%201142' | jq .  
    example = {
        "value": [
            {
                "WEATHER_STATION_GUID": "<weather_station_guid>",
                "STATION_STATUS_CODE": "ACTIVE",
                "STATION_STATUS_DESC": "Active",
                "STATION_CODE": 1142,
                "STATION_ACRONYM": "14G",
                "STATION_NAME": "14G (CRD)",
                "SITE_TYPE_CODE": "EXTERNAL",
                "SITE_TYPE_DESC": "External",
                "INFLUENCING_ASPECT_CODE": "FLAT",
                "INFLUENCING_ASPECT_DESC": "Flat",
                "FIRE_CENTRE_ORG_UNIT_IDENT": 50,
                "FIRE_CENTRE": "Coastal Fire Centre",
                "ZONE_ORG_UNIT_IDENTIFIER": 54,
                "FIRE_ZONE": "South Island Zone",
                "OVER_WINTER_PRECIP_ADJ_IND": "N",
                // "PLUVIO_SNOW_GUAGE_IND": "N",
                "LATITUDE": 50.0167,
                "LONGITUDE": -128.1,
                "ELEVATION_M": 1,
                "INFLUENCING_SLOPE": 0,
                "WINDSPEED_ADJUSTMENT_HEIGHT": "9.0_11.9",
                "WINDSPEED_ADJUSTMENT_ROUGHNESS": 1,
                "INSTALLATION_TIMESTAMP_MSEC": 1345964400000,
                "LAST_UPDATED_TIMESTAMP_MSEC": 1796667632204
            }
        ]
    }
}
